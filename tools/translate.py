"""Creates a language file by sending the English texts to a translation provider.

The result is a normal language file. Import it in the app with "Add language file…",
or keep it in translations/ and open a pull request.

Examples (the API key comes from an environment variable, never from the command line):

  export GOOGLE_TRANSLATE_API_KEY=...
  python3 -I tools/translate.py --provider google --to fr --name "Français"

  export DEEPL_API_KEY=...
  python3 -I tools/translate.py --provider deepl --to pt-BR --name "Português (Brasil)"

  export ANTHROPIC_API_KEY=...
  python3 -I tools/translate.py --provider claude --to Japanese --locale ja --name "日本語"

  python3 -I tools/translate.py --self-test

Providers and their environment variables:
  google         GOOGLE_TRANSLATE_API_KEY            Cloud Translation v2, the most languages
  deepl          DEEPL_API_KEY                       strong for European languages, free keys end in ":fx"
  azure          AZURE_TRANSLATOR_KEY                Microsoft Translator, also AZURE_TRANSLATOR_REGION (optional)
                                                     and AZURE_TRANSLATOR_ENDPOINT (optional)
  libretranslate LIBRETRANSLATE_URL (default http://localhost:5000), LIBRETRANSLATE_API_KEY (optional)
                                                     open source, can run on your own machine, nothing leaves it
  claude         ANTHROPIC_API_KEY                   an AI model, good at short UI texts and keeping {placeholders}

Only the English app texts in translations/en-US.json are sent to the provider, nothing about you.
Machine translations should be checked by someone who speaks the language.
"""
import argparse
import html
import json
import os
import re
import sys
import urllib.error
import urllib.parse
import urllib.request
from pathlib import Path

TRANSLATIONS_FOLDER = Path(__file__).resolve().parent.parent / "translations"
PLACEHOLDER = re.compile(r"\{\w+\}")
BATCH_SIZE = 40


def post_json(url, body, headers):
    request = urllib.request.Request(
        url,
        data=json.dumps(body).encode("utf-8"),
        headers={"Content-Type": "application/json", **headers},
        method="POST",
    )
    try:
        with urllib.request.urlopen(request, timeout=60) as response:
            return json.loads(response.read().decode("utf-8"))
    except urllib.error.HTTPError as error:
        sys.exit(f"{url} answered {error.code}: {error.read().decode('utf-8', 'replace')[:300]}")
    except urllib.error.URLError as error:
        sys.exit(f"Could not reach {url}: {error.reason}")


def need_env(name):
    value = os.environ.get(name)
    if not value:
        sys.exit(f"Set the environment variable {name} first.")
    return value


# Providers translate HTML, and keep tags such as <span class="notranslate"> as they are.
# So every {placeholder} is wrapped in one, and unwrapped again afterwards.

def protect(text, opening, closing):
    return PLACEHOLDER.sub(lambda match: opening + match.group(0) + closing, text)


def unprotect(text, opening, closing):
    pattern = re.escape(opening) + r"\s*(\{\w+\})\s*" + re.escape(closing)
    return html.unescape(re.sub(pattern, r"\1", text))


GOOGLE_TAGS = ('<span class="notranslate" translate="no">', "</span>")
DEEPL_TAGS = ("<x>", "</x>")


def translate_google(texts, target):
    key = need_env("GOOGLE_TRANSLATE_API_KEY")
    answer = post_json(
        "https://translation.googleapis.com/language/translate/v2",
        {"q": [protect(text, *GOOGLE_TAGS) for text in texts], "source": "en", "target": target, "format": "html"},
        {"X-goog-api-key": key},
    )
    return [unprotect(item["translatedText"], *GOOGLE_TAGS) for item in answer["data"]["translations"]]


def translate_deepl(texts, target):
    key = need_env("DEEPL_API_KEY")
    host = "api-free.deepl.com" if key.endswith(":fx") else "api.deepl.com"
    answer = post_json(
        f"https://{host}/v2/translate",
        {
            "text": [protect(text, *DEEPL_TAGS) for text in texts],
            "source_lang": "EN",
            "target_lang": target.upper(),
            "tag_handling": "xml",
            "ignore_tags": ["x"],
        },
        {"Authorization": f"DeepL-Auth-Key {key}"},
    )
    return [unprotect(item["text"], *DEEPL_TAGS) for item in answer["translations"]]


def translate_azure(texts, target):
    key = need_env("AZURE_TRANSLATOR_KEY")
    endpoint = os.environ.get("AZURE_TRANSLATOR_ENDPOINT", "https://api.cognitive.microsofttranslator.com")
    headers = {"Ocp-Apim-Subscription-Key": key}
    if os.environ.get("AZURE_TRANSLATOR_REGION"):
        headers["Ocp-Apim-Subscription-Region"] = os.environ["AZURE_TRANSLATOR_REGION"]
    url = f"{endpoint}/translate?api-version=3.0&from=en&to={urllib.parse.quote(target)}&textType=html"
    answer = post_json(url, [{"Text": protect(text, *GOOGLE_TAGS)} for text in texts], headers)
    return [unprotect(item["translations"][0]["text"], *GOOGLE_TAGS) for item in answer]


def translate_libretranslate(texts, target):
    base = os.environ.get("LIBRETRANSLATE_URL", "http://localhost:5000").rstrip("/")
    body = {"q": [protect(text, *GOOGLE_TAGS) for text in texts], "source": "en", "target": target, "format": "html"}
    if os.environ.get("LIBRETRANSLATE_API_KEY"):
        body["api_key"] = os.environ["LIBRETRANSLATE_API_KEY"]
    answer = post_json(f"{base}/translate", body, {})
    return [unprotect(text, *GOOGLE_TAGS) for text in answer["translatedText"]]


def translate_claude(texts, target, model="claude-sonnet-5-5"):
    key = need_env("ANTHROPIC_API_KEY")
    prompt = (
        f"Translate these user interface texts of a stand/sit reminder app from English into {target}. "
        "Rules: keep every {placeholder} exactly as written, keep ':05', ':15' and '·' as they are, "
        "use short natural wording, 'stand' and 'sit' mean the body posture. "
        "Reply with only a JSON array of the translated strings, in the same order and the same length.\n\n"
        + json.dumps(texts, ensure_ascii=False)
    )
    answer = post_json(
        "https://api.anthropic.com/v1/messages",
        {"model": model, "max_tokens": 8000, "messages": [{"role": "user", "content": prompt}]},
        {"x-api-key": key, "anthropic-version": "2023-06-01"},
    )
    reply = "".join(block["text"] for block in answer["content"] if block["type"] == "text")
    start, end = reply.find("["), reply.rfind("]")
    if start == -1 or end == -1:
        sys.exit("The model did not answer with a JSON array.")
    return json.loads(reply[start:end + 1])


PROVIDERS = {
    "google": translate_google,
    "deepl": translate_deepl,
    "azure": translate_azure,
    "libretranslate": translate_libretranslate,
    "claude": translate_claude,
}


def build_language(english, translate, target, name, locale):
    """Returns (language file as a dict, keys that stayed English)."""
    keys = [key for key in english if not key.startswith("_")]
    sources = [english[key] for key in keys]
    translated = []
    for start in range(0, len(sources), BATCH_SIZE):
        batch = translate(sources[start:start + BATCH_SIZE], target)
        if len(batch) != len(sources[start:start + BATCH_SIZE]):
            sys.exit("The provider returned a different number of texts than it was sent.")
        translated += batch

    language = {"_name": name, "_locale": locale}
    kept_english = []
    for key, source, text in zip(keys, sources, translated):
        # A broken {placeholder} would show up as garbage in the app, so keep the English text.
        if sorted(PLACEHOLDER.findall(text)) != sorted(PLACEHOLDER.findall(source)):
            text = source
            kept_english.append(key)
        language[key] = text
    return language, kept_english


def self_test():
    # placeholders survive the wrap and unwrap
    for tags in (GOOGLE_TAGS, DEEPL_TAGS):
        wrapped = protect("{kind} · {date}, {time}", *tags)
        assert unprotect(wrapped, *tags) == "{kind} · {date}, {time}"
        assert unprotect(wrapped.replace("{kind}", " {kind} "), *tags) == "{kind} · {date}, {time}"
    assert unprotect("It&#39;s", *GOOGLE_TAGS) == "It's"

    english = json.loads((TRANSLATIONS_FOLDER / "en-US.json").read_text(encoding="utf-8"))

    # a provider that keeps placeholders: everything is translated
    language, kept = build_language(english, lambda texts, target: [text + "~" for text in texts], "xx", "Test", "xx")
    assert kept == [] and language["quit"] == "Quit~" and language["_locale"] == "xx"

    # a provider that destroys placeholders: those texts stay English
    language, kept = build_language(english, lambda texts, target: [PLACEHOLDER.sub("", text) for text in texts], "xx", "Test", "xx")
    assert "slot_line" in kept and language["slot_line"] == english["slot_line"]

    # each provider builds its request and reads its answer the way the provider documents
    sent = []

    def fake_post(url, body, headers):
        sent.append((url, body, headers))
        if "googleapis" in url:
            return {"data": {"translations": [{"translatedText": "A {kind} B"}]}}
        if "deepl" in url:
            return {"translations": [{"text": "A {kind} B"}]}
        if "microsofttranslator" in url:
            return [{"translations": [{"text": "A {kind} B", "to": "fr"}]}]
        if "anthropic" in url:
            return {"content": [{"type": "text", "text": 'Here you go: ["A {kind} B"]'}]}
        return {"translatedText": ["A {kind} B"]}

    global post_json
    real_post_json, post_json = post_json, fake_post
    os.environ.update({"GOOGLE_TRANSLATE_API_KEY": "k", "DEEPL_API_KEY": "k:fx", "AZURE_TRANSLATOR_KEY": "k", "ANTHROPIC_API_KEY": "k"})
    try:
        for name, function in PROVIDERS.items():
            assert function(["{kind} text"], "fr") == ["A {kind} B"], name
    finally:
        post_json = real_post_json
    assert sent[0][2] == {"X-goog-api-key": "k"} and sent[0][1]["format"] == "html"
    assert sent[1][0].startswith("https://api-free.deepl.com") and sent[1][1]["target_lang"] == "FR"
    assert "to=fr" in sent[2][0] and sent[2][2]["Ocp-Apim-Subscription-Key"] == "k"
    print("self-test passed (providers were not contacted)")


def main():
    parser = argparse.ArgumentParser(description="Create a language file with a translation provider.")
    parser.add_argument("--provider", choices=sorted(PROVIDERS))
    parser.add_argument("--to", help="target language as the provider names it, for example fr, pt-BR, zh-Hans")
    parser.add_argument("--name", help='name shown in the language menu, for example "Français"')
    parser.add_argument("--locale", help="language code of the file (default: the value of --to)")
    parser.add_argument("--model", default="claude-sonnet-5-5", help="model for --provider claude")
    parser.add_argument("--out", default=str(TRANSLATIONS_FOLDER), help="folder for the new file")
    parser.add_argument("--force", action="store_true", help="overwrite an existing file")
    parser.add_argument("--self-test", action="store_true", help="run the built-in checks and exit")
    args = parser.parse_args()

    if args.self_test:
        self_test()
        return
    if not (args.provider and args.to and args.name):
        parser.error("--provider, --to and --name are required")

    locale = args.locale or args.to
    if not re.fullmatch(r"[A-Za-z0-9-]+", locale):
        parser.error("--locale may only contain letters, digits and dashes")
    destination = Path(args.out) / f"{locale}.json"
    if destination.exists() and not args.force:
        sys.exit(f"{destination} already exists, use --force to overwrite it.")

    english = json.loads((TRANSLATIONS_FOLDER / "en-US.json").read_text(encoding="utf-8"))
    translate = PROVIDERS[args.provider]
    if args.provider == "claude":
        translate = lambda texts, target: translate_claude(texts, target, args.model)

    language, kept_english = build_language(english, translate, args.to, args.name, locale)
    destination.parent.mkdir(parents=True, exist_ok=True)
    destination.write_text(json.dumps(language, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")

    print(f"Wrote {destination}")
    if kept_english:
        print("These texts stayed English because the provider changed a {placeholder}: " + ", ".join(kept_english))
    print("Next: import the file with 'Add language file…' in the app. Have a native speaker check it.")


if __name__ == "__main__":
    main()

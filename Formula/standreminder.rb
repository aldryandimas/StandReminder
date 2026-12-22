class Standreminder < Formula
  desc "Menu bar reminder to stand up and sit down on a schedule you set"
  homepage "https://github.com/aldryandimas/StandReminder"
  url "https://github.com/aldryandimas/StandReminder/archive/refs/tags/v1.0.0.tar.gz"
  sha256 "e68341cb4ec3e5a8bf536857238fb65d6a7f69e4ac50fa3aa78be1ec43cf4175"
  license "MIT"

  depends_on :macos

  def install
    system "swiftc", "-O", "StandReminder.swift", "-o", "StandReminder"

    app = prefix/"StandReminder.app"
    (app/"Contents/MacOS").install "StandReminder"
    (app/"Contents").install "Info.plist"
    (app/"Contents/Resources").install "AppIcon.icns", "translations"
    # Notifications only work for a signed app. An ad-hoc signature is enough for an app built on this Mac.
    system "codesign", "--force", "--sign", "-", app

    (bin/"standreminder").write <<~SH
      #!/bin/bash
      exec open "#{opt_prefix}/StandReminder.app"
    SH
  end

  # brew services start standreminder: starts the app at every login, and does not restart it after you quit it.
  service do
    run [opt_prefix/"StandReminder.app/Contents/MacOS/StandReminder"]
  end

  def caveats
    <<~EOS
      Start StandReminder now:
        standreminder

      Start it automatically at every login:
        brew services start standreminder

      When macOS asks, allow notifications. To keep each notification on screen until you click it:
        System Settings > Notifications > StandReminder > Alerts
    EOS
  end

  test do
    assert_predicate prefix/"StandReminder.app/Contents/MacOS/StandReminder", :executable?
    system "codesign", "--verify", prefix/"StandReminder.app"
  end
end

class Standreminder < Formula
  desc "Menu bar reminder to stand up and sit down on a schedule you set"
  homepage "https://github.com/aldryandimas/StandReminder"
  url "https://github.com/aldryandimas/StandReminder/archive/refs/tags/v1.1.0.tar.gz"
  sha256 "136b1626cfef7f5f6d361bc677a096133c2daf50b77f23e50f6371c4cee2ae1e"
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

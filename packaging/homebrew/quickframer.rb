# Homebrew formula for the kimjj81/homebrew-tap repository (Formula/quickframer.rb).
# On each release: update `url` to the new tag and `sha256` to
#   curl -L <url> | shasum -a 256
class Quickframer < Formula
  desc "YouTube-style thumbnails from photos or video clips, with a Finder Quick Action"
  homepage "https://github.com/kimjj81/quickframer"
  url "https://github.com/kimjj81/quickframer/archive/refs/tags/v0.1.0.tar.gz"
  sha256 "62762955ac76598520b02e2f1a2523888ec02eb246a80c295f9a01527569f9b8"
  license "MIT"
  head "https://github.com/kimjj81/quickframer.git", branch: "main"

  depends_on xcode: ["15.0", :build]
  depends_on macos: :ventura

  def install
    system "swift", "build", "--disable-sandbox", "-c", "release"
    bin.install ".build/release/quickframer"
  end

  def caveats
    <<~EOS
      To add "Make Thumbnails (QuickFramer)" to Finder's right-click Quick Actions:
        quickframer install-quick-action
      Remove it with:
        quickframer uninstall-quick-action
    EOS
  end

  test do
    assert_match version.to_s, shell_output("#{bin}/quickframer --version")
  end
end

# Homebrew formula for the kimjj81/homebrew-tap repository (Formula/quickframer.rb).
# On each release: update `url` to the new tag and `sha256` to
#   curl -L <url> | shasum -a 256
class Quickframer < Formula
  desc "Frame photos with camera, lens and exposure info, from a Finder Quick Action"
  homepage "https://github.com/kimjj81/quickframer"
  url "https://github.com/kimjj81/quickframer/archive/refs/tags/v0.2.0.tar.gz"
  sha256 "7e27102e7a9d9e4000c082aaf91703d1e564165a86d288660b579d3e7305edb0"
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
      To add "Add EXIF Frame (QuickFramer)" to Finder's right-click Quick Actions:
        quickframer install-quick-action
      Remove it with:
        quickframer uninstall-quick-action
    EOS
  end

  test do
    assert_match version.to_s, shell_output("#{bin}/quickframer --version")
  end
end

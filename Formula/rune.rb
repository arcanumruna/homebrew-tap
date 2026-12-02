class Rune < Formula
  desc "Command-line client for Rune: QL console, schemas, catalog and security"
  homepage "https://github.com/arcanumruna/homebrew-tap"
  version "0.1.12"
  license :cannot_represent

  on_macos do
    on_arm do
      url "https://github.com/arcanumruna/homebrew-tap/releases/download/rune-v0.1.12/rune-0.1.12-darwin-arm64.tar.gz"
      sha256 "298e5d9a5eb29b25b64172f225ed35dba0f73f13443da200355e72c0a0e249cf"
    end
    on_intel do
      url "https://github.com/arcanumruna/homebrew-tap/releases/download/rune-v0.1.12/rune-0.1.12-darwin-amd64.tar.gz"
      sha256 "71758d9e90a93a0a0ea7e2cc6f8f63d1cff57047935b8324e29750c515f947ef"
    end
  end

  on_linux do
    on_arm do
      url "https://github.com/arcanumruna/homebrew-tap/releases/download/rune-v0.1.12/rune-0.1.12-linux-arm64.tar.gz"
      sha256 "b8c9f846d8a6d733cf16420299b2df3afb3f031cdd4f71156a081ea5b8e9f696"
    end
    on_intel do
      url "https://github.com/arcanumruna/homebrew-tap/releases/download/rune-v0.1.12/rune-0.1.12-linux-amd64.tar.gz"
      sha256 "8093f049a3a0d1b6918de621b294b0e768efffdad04afe130df527144bc0a389"
    end
  end

  conflicts_with "rune", because: "both install a `rune` binary"

  def install
    bin.install "rune"
  end

  test do
    assert_match "Usage:", shell_output("#{bin}/rune 2>&1", 1)
    refute_match "live mode requires", shell_output("#{bin}/rune schema list --broker 127.0.0.1:1 2>&1", 1)
  end
end

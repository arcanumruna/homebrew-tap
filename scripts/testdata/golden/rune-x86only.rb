class Rune < Formula
  desc "Command-line client for Rune: QL console, schemas, catalog and security"
  homepage "https://github.com/arcanumruna/homebrew-tap"
  version "0.1.7"
  license :cannot_represent

  on_macos do
    on_arm do
      url "https://github.com/arcanumruna/homebrew-tap/releases/download/rune-v0.1.7/rune-0.1.7-darwin-amd64.tar.gz"
      sha256 "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
    end
    on_intel do
      url "https://github.com/arcanumruna/homebrew-tap/releases/download/rune-v0.1.7/rune-0.1.7-darwin-amd64.tar.gz"
      sha256 "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
    end
  end

  on_linux do
    on_arm do
      url "https://github.com/arcanumruna/homebrew-tap/releases/download/rune-v0.1.7/rune-0.1.7-linux-arm64.tar.gz"
      sha256 "dddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddd"
    end
    on_intel do
      url "https://github.com/arcanumruna/homebrew-tap/releases/download/rune-v0.1.7/rune-0.1.7-linux-amd64.tar.gz"
      sha256 "cccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccc"
    end
  end

  conflicts_with "rune", because: "both install a `rune` binary"

  def install
    bin.install "rune"
  end

  def caveats
    on_macos do
      on_arm do
        <<~EOS
          rune is an Intel (x86_64) build. On Apple Silicon it runs under Rosetta 2.
          Install Rosetta once with: softwareupdate --install-rosetta --agree-to-license
        EOS
      end
    end
  end

  test do
    assert_match "Usage:", shell_output("#{bin}/rune 2>&1", 1)
    refute_match "live mode requires", shell_output("#{bin}/rune schema list --broker 127.0.0.1:1 2>&1", 1)
  end
end

class Rune < Formula
  desc "Command-line client for Rune: QL console, schemas, catalog and security"
  homepage "https://github.com/arcanumruna/homebrew-tap"
  version "0.1.11"
  license :cannot_represent

  on_macos do
    on_arm do
      url "https://github.com/arcanumruna/homebrew-tap/releases/download/rune-v0.1.11/rune-0.1.11-darwin-amd64.tar.gz"
      sha256 "fb39ac410b91c9712a7b19b1f9aba59ee3f139a2e2fecabb1a6bd5b24a1ed8a8"
    end
    on_intel do
      url "https://github.com/arcanumruna/homebrew-tap/releases/download/rune-v0.1.11/rune-0.1.11-darwin-amd64.tar.gz"
      sha256 "fb39ac410b91c9712a7b19b1f9aba59ee3f139a2e2fecabb1a6bd5b24a1ed8a8"
    end
  end

  on_linux do
    on_arm do
      url "https://github.com/arcanumruna/homebrew-tap/releases/download/rune-v0.1.11/rune-0.1.11-linux-arm64.tar.gz"
      sha256 "08b8858cf710c4674a29fb6b9b9b0f2f4ca15d3e48b8b02c281ad58afad9dd68"
    end
    on_intel do
      url "https://github.com/arcanumruna/homebrew-tap/releases/download/rune-v0.1.11/rune-0.1.11-linux-amd64.tar.gz"
      sha256 "7ce4ee364a82bd90680102f183a8b1b1687dea25ddf8abfd0c2d8cfcc4afacd7"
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

class Rune < Formula
  desc "Command-line client for Rune: QL console, schemas, catalog and security"
  homepage "https://github.com/arcanumruna/homebrew-tap"
  version "0.1.8"
  license :cannot_represent

  on_macos do
    on_arm do
      url "https://github.com/arcanumruna/homebrew-tap/releases/download/rune-v0.1.8/rune-0.1.8-darwin-amd64.tar.gz"
      sha256 "e13ebca99b5290746bc119c0081f201eb0586700db3959fd409fefc52673caf5"
    end
    on_intel do
      url "https://github.com/arcanumruna/homebrew-tap/releases/download/rune-v0.1.8/rune-0.1.8-darwin-amd64.tar.gz"
      sha256 "e13ebca99b5290746bc119c0081f201eb0586700db3959fd409fefc52673caf5"
    end
  end

  on_linux do
    on_arm do
      url "https://github.com/arcanumruna/homebrew-tap/releases/download/rune-v0.1.8/rune-0.1.8-linux-arm64.tar.gz"
      sha256 "6e9a031266400fca3a1d7d248b0468f0f615c8b83cea8e4a58a6df28974b91b7"
    end
    on_intel do
      url "https://github.com/arcanumruna/homebrew-tap/releases/download/rune-v0.1.8/rune-0.1.8-linux-amd64.tar.gz"
      sha256 "3d93d0df64bcb98d26d787184746e475208e67846eb6aea4c44bec11067e26d1"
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

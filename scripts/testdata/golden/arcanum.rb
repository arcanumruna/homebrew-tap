class Arcanum < Formula
  desc "Platform CLI for Arcanum: auth, projects, config and services"
  homepage "https://github.com/arcanumruna/homebrew-tap"
  version "0.2.0"

  on_macos do
    on_arm do
      url "https://github.com/arcanumruna/homebrew-tap/releases/download/arcanum-v0.2.0/arcanum-0.2.0-darwin-arm64.tar.gz"
      sha256 "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"
    end
    on_intel do
      url "https://github.com/arcanumruna/homebrew-tap/releases/download/arcanum-v0.2.0/arcanum-0.2.0-darwin-amd64.tar.gz"
      sha256 "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
    end
  end

  on_linux do
    on_arm do
      url "https://github.com/arcanumruna/homebrew-tap/releases/download/arcanum-v0.2.0/arcanum-0.2.0-linux-arm64.tar.gz"
      sha256 "dddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddd"
    end
    on_intel do
      url "https://github.com/arcanumruna/homebrew-tap/releases/download/arcanum-v0.2.0/arcanum-0.2.0-linux-amd64.tar.gz"
      sha256 "cccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccc"
    end
  end

  def install
    bin.install "arcanum"
  end

  test do
    assert_match "arcanum #{version}", shell_output("#{bin}/arcanum --version")
  end
end

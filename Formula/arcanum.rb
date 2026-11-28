class Arcanum < Formula
  desc "Platform CLI for Arcanum: auth, projects, config and services"
  homepage "https://github.com/arcanumruna/homebrew-tap"
  version "0.2.0"

  on_macos do
    on_arm do
      url "https://github.com/arcanumruna/homebrew-tap/releases/download/arcanum-v0.2.0/arcanum-0.2.0-darwin-arm64.tar.gz"
      sha256 "429e10671cd30704ca13acee4e6cbbd404ec02c2397fa206fadf1e61b945cf6b"
    end
    on_intel do
      url "https://github.com/arcanumruna/homebrew-tap/releases/download/arcanum-v0.2.0/arcanum-0.2.0-darwin-amd64.tar.gz"
      sha256 "1dcfa1f81398a7c399ee02e2b3f74009e364e1ad7bc0b601eb7ef51475cdb584"
    end
  end

  on_linux do
    on_arm do
      url "https://github.com/arcanumruna/homebrew-tap/releases/download/arcanum-v0.2.0/arcanum-0.2.0-linux-arm64.tar.gz"
      sha256 "732cf31898092c708c36e951ab526e56c68ce0f0a9e14597577b0c8f04df6fe0"
    end
    on_intel do
      url "https://github.com/arcanumruna/homebrew-tap/releases/download/arcanum-v0.2.0/arcanum-0.2.0-linux-amd64.tar.gz"
      sha256 "c94809474412627363f16ea8924c7481dd7d0aec6a01741c446ea061bd497dc0"
    end
  end

  def install
    bin.install "arcanum"
  end

  test do
    assert_match "arcanum #{version}", shell_output("#{bin}/arcanum --version")
  end
end

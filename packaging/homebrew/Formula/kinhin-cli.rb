# Rendered by packaging/homebrew/render.sh from RabinApps/kinhin; edit the template there, not the tap.
class KinhinCli < Formula
  desc "Self-hosted CI runners in disposable VMs and containers (command-line)"
  homepage "https://kinhin.dev/"
  version "@VERSION@"
  license "Apache-2.0"

  on_macos do
    depends_on arch: :arm64
    depends_on macos: :sequoia

    on_arm do
      url "https://github.com/RabinApps/kinhin/releases/download/v@VERSION@/kinhin-cli-@VERSION@-arm64.zip"
      sha256 "@SHA256_MACOS_ARM64@"
    end
  end

  on_linux do
    on_arm do
      url "https://github.com/RabinApps/kinhin/releases/download/v@VERSION@/kinhin-cli-@VERSION@-linux-arm64.tar.gz"
      sha256 "@SHA256_LINUX_ARM64@"
    end
    on_intel do
      url "https://github.com/RabinApps/kinhin/releases/download/v@VERSION@/kinhin-cli-@VERSION@-linux-x86_64.tar.gz"
      sha256 "@SHA256_LINUX_X86_64@"
    end
  end

  def install
    bin.install "kinhin"
  end

  test do
    assert_equal "kinhin #{version}", shell_output("#{bin}/kinhin version").strip
  end
end

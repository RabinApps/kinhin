import Foundation

extension ConfigLoader {
    /// The starter config on a Linux host, where jobs run in Docker.
    static func linuxTemplate(platform: LinuxPlatform = .native) -> String {
        """
        # kinhin configuration
        # Location: ~/.local/share/Kinhin/config.yaml

        # Config schema version (optional, absent = 1). Unknown keys are an error.
        version: 1

        # The forges this fleet serves: one account per scope and token (kinhin auth set --account NAME).
        # Uncomment the entry you need:
        # accounts:
        #   - name: github
        #     forge: github
        #     scope: "your-org/your-repo"   # or just "your-org"
        #   - name: gitea
        #     forge: gitea
        #     scope: "owner/name"
        #     instance: "https://gitea.example.com"

        # Labels jobs must request to be picked up by this fleet.
        labels: ["self-hosted", "linux", "\(platform.runnerLabel)"]

        # Concurrency bounds. kinhin scales between these based on queued work.
        min_runners: 0
        max_runners: 2

        # Host headroom kept free.
        reserve:
          cpu: 1
          memory_gb: 2
          disk_gb: 10

        # Linux hosts run jobs in Docker containers.
        runtimes:
          default: docker

        # Prepare the image first: kinhin image prepare --docker
        docker:
          image: "kinhin-ci-linux"
          base_image: "ubuntu:24.04"   # Debian/Ubuntu-based
          cpus: 2
          memory_gb: 4
          max_slots: 4
        """
    }
}

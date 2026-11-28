#!/usr/bin/env bash
# Prints the Homebrew cask for a release. Usage: scripts/cask.sh <version> <sha256>
set -euo pipefail
VERSION="$1"
SHA256="$2"
cat <<CASK
cask "sweeper" do
  version "${VERSION}"
  sha256 "${SHA256}"

  url "https://github.com/jagadishg/sweeper/releases/download/v#{version}/Sweeper-v#{version}.zip",
      verified: "github.com/jagadishg/sweeper/"
  name "Sweeper"
  desc "See what's using disk space and reclaim it safely"
  homepage "https://github.com/jagadishg/sweeper"

  livecheck do
    url :url
    strategy :github_latest
  end

  depends_on macos: ">= :sonoma"

  app "Sweeper.app"

  # Release builds are ad-hoc signed, not notarized.
  postflight do
    system_command "/usr/bin/xattr", args: ["-dr", "com.apple.quarantine", "#{appdir}/Sweeper.app"]
  end

  zap trash: [
    "~/Library/Preferences/io.github.jagadishg.sweeper.plist",
    "~/Library/Saved Application State/io.github.jagadishg.sweeper.savedState",
  ]
end
CASK

cask "slinky" do
  version "2.0.1"
  sha256 "3bf64fe0a84f79b2b8354cb5d17012804c3e1e0d922cfb1ef517eb1c36fad694"

  url "https://github.com/heyderekj/slinky/releases/download/v#{version}/Slinky-#{version}.zip"
  name "Slinky"
  desc "Keeps secrets out of files: API keys, .env variables and recovery codes"
  homepage "https://slinkyfiles.com"

  depends_on arch: :arm64
  depends_on macos: :sequoia

  app "Slinky.app"
end

cask "slinky" do
  version "2.1.0"
  sha256 "92123f909a018dc816ce5d7c41a07f1bb097f9d39f1c3d75f77c1c8405f0dbd4"

  url "https://github.com/heyderekj/slinky/releases/download/v#{version}/Slinky-#{version}.zip"
  name "Slinky"
  desc "Keeps secrets out of files: API keys, .env variables and recovery codes"
  homepage "https://slinkyfiles.com"

  depends_on arch: :arm64
  depends_on macos: :sequoia

  app "Slinky.app"
end

cask "slinky" do
  version "2.0.2"
  sha256 "86dd997a6e44b57b33597abcffb336d9edd5c611a29b4df620f894a04b81994b"

  url "https://github.com/heyderekj/slinky/releases/download/v#{version}/Slinky-#{version}.zip"
  name "Slinky"
  desc "Keeps secrets out of files: API keys, .env variables and recovery codes"
  homepage "https://slinkyfiles.com"

  depends_on arch: :arm64
  depends_on macos: :sequoia

  app "Slinky.app"
end

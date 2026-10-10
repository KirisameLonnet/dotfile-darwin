{ config, ... }:
{
  # The default Nix profile allows Ait upgrades without running system or
  # Home Manager activation (including Homebrew/npm updates).
  # Install .#ait with `nix profile add .#ait`; Nix owns the app and generations.
  home.file."Applications/Ait.app".source = config.lib.file.mkOutOfStoreSymlink
    "${config.home.homeDirectory}/.nix-profile/Applications/Ait.app";
}

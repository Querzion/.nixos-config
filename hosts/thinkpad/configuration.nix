{ config, pkgs, inputs, ... }:

{
  imports = [
    ./hardware-configuration.nix
    ./boot.nix
    ./battery.nix
    ./bluetooth.nix
    ./locale.nix
    ./network.nix
    ./services.nix
    ./users.nix
    ./fonts.nix
    ./virtualization.nix
    ./app-packages
  ];

  nixpkgs.config.allowUnfree = true;
  nixpkgs.config.android_sdk.accept_license = true;

  nix.settings.experimental-features = [
    "nix-command"
    "flakes"
  ];

  system.stateVersion = "26.05";
}

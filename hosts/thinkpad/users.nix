{ config, pkgs, ... }:

{
  users.users.querzion = {
    isNormalUser = true;
    description  = "Slisk Lindqvist";
    extraGroups  = [ "networkmanager" "wheel" "bluetooth" "input" "docker" "kvm" ];
    shell        = pkgs.bash;
  };
}

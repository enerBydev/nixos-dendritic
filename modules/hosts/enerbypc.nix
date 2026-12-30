{ config, ... }:
let
  hostName = "enerbypc";
  inherit (config.dendritic) userName;
  hostModule = { pkgs, ... }: {
    imports = [
      ../_hardware/enerbypc.nix
    ]
    ++ (with config.flake.modules.nixos; [
      base
      filesystem-btrfs
      power-hibernation
      network-manager
      desktop-cosmic
      audio-pipewire
      firefox
      thunderbird
      printing
      openssh
      gaming-steam
      gaming-geforcenow
      multimedia-obs
      user-enerby
    ]);

    networking.hostName = hostName;
    networking.firewall.allowedTCPPorts = [ 22 ];

    home-manager.users.${userName}.imports = with config.flake.modules.homeManager; [
      gui-apps
      gaming-mangohud
      gaming-apps
      multimedia-apps
    ];

    environment.systemPackages = [
      (import ../_lib/mk-ssh-welcome.nix {
        inherit pkgs;
        inherit hostName;
        profile = "Daily PC personal";
        role = "Ocio, multimedia, navegador personal y gaming";
        network = "LAN doméstica";
        greeting = "Bienvenido a tu PC personal";
      })
    ];
  };
in
{
  dendritic.hosts.${hostName} = hostModule;
}

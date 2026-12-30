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
      network-manager
      desktop-cosmic
      audio-pipewire
      firefox
      thunderbird
      printing
      openssh
      gaming-steam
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
        hostName = "enerbypc";
        profile = "Daily PC personal";
        role = "Ocio, multimedia, navegador personal y gaming";
        network = "LAN doméstica";
        greeting = "Bienvenido a tu PC personal";
      })
    ];
  };
in
{
  flake.modules.nixos."host-${hostName}" = hostModule;
  dendritic.hosts.${hostName} = hostModule;
}

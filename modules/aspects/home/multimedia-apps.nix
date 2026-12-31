{ config, ... }:
{
  flake.modules.homeManager.multimedia-apps = { pkgs, ... }: {
    imports = [ config.flake.modules.homeManager.design-apps ];

    home.packages = with pkgs; [
      vlc
      mpv
      ffmpeg
      yt-dlp
      qbittorrent
      audacity
      handbrake
      pavucontrol
      easyeffects
      telegram-desktop
      # `libreoffice` también está en `work-apps`: ambos perfiles no coexisten
      # hoy (enerbypc vs enerbywork), por lo que la duplicación latente es
      # intencional y mínima.
      libreoffice
      spotify
      discord
    ];
  };
}

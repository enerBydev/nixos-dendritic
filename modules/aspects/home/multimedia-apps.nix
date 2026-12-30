_: {
  flake.modules.homeManager.multimedia-apps = { pkgs, ... }: {
    home.packages = with pkgs; [
      vlc
      mpv
      ffmpeg
      yt-dlp
      qbittorrent
      gimp
      krita
      inkscape
      blender
      audacity
      handbrake
      pavucontrol
      easyeffects
      telegram-desktop
      libreoffice
      spotify
      discord
    ];
  };
}

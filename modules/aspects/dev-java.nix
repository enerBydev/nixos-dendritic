_: {
  flake.modules.nixos.dev-java = { pkgs, ... }: {
    environment.systemPackages = with pkgs; [
      jdk
      maven
      gradle
      kotlin
      jdt-language-server
      java-language-server
    ];
  };
}

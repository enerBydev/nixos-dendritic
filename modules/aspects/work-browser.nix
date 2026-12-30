_: {
  flake.modules.nixos.work-browser = { pkgs, ... }: {
    programs.firefox = {
      enable = true;
      package = pkgs.firefox-esr;
      policies = {
        DisableTelemetry = true;
        DisableFirefoxStudies = true;
        DisablePocket = true;
        DisableFeedbackCommands = true;
        OfferToSaveLogins = false;
        PasswordManagerEnabled = false;
      };
    };
  };
}

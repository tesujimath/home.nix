{ config, lib, ... }:

let
  omlx = config.local-llms.omlx;
  modelhub = config.datacom.modelhub or { };
  inherit (lib) mkEnableOption mkIf;

  omlxBaseUrl = "http://localhost:8000/v1";
  omlxApiKeyEnv = "LOCALHOST_OMLX_APIKEY";
  omlxModel = "Qwen4-35B-A3B-oQ4e-mtp";
  omlxContextWindow = 262144;
in
{
  options.local-llms.omlx = {
    dirge.enable = mkEnableOption "oMLX as the provider for dirge";
  };

  config = {
    # Both would write dirge's config file.
    assertions = [{
      assertion = !(omlx.dirge.enable && (modelhub.enable or false) && (modelhub.dirge.enable or false));
      message = "local-llms.omlx.dirge and datacom.modelhub.dirge can't both be enabled";
    }];

    xdg.configFile = mkIf omlx.dirge.enable {
      "dirge/config.json".text = builtins.toJSON {
        provider = "omlx";
        max_tokens = 32768; # thinking consumes output tokens
        providers.omlx = {
          provider_type = "openai";
          base_url = omlxBaseUrl;
          api_key_env = omlxApiKeyEnv;
          model = omlxModel;
          context_window = omlxContextWindow;
          allow_insecure = true; # loopback only
        };
      };
    };
  };
}

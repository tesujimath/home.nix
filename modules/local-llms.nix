{ config, lib, pkgs, ... }:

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
    codex.enable = mkEnableOption "oMLX as the default provider for codex";
  };

  config = {
    # Both would write the same config files.
    assertions = map
      (agent: {
        assertion = !(omlx.${agent}.enable && (modelhub.enable or false) && (modelhub.${agent}.enable or false));
        message = "local-llms.omlx.${agent} and datacom.modelhub.${agent} can't both be enabled";
      }) [ "dirge" "codex" ];

    # Codex writes to config.toml at runtime, so merge into the mutable file
    # rather than linking it, as the modelhub module does.
    home.activation.codexOmlxConfig =
      let
        settings = pkgs.writeText "codex-omlx-config.json" (builtins.toJSON {
          model = omlxModel;
          model_provider = "omlx";
          model_context_window = omlxContextWindow;
          model_providers.omlx = {
            name = "oMLX";
            base_url = omlxBaseUrl;
            wire_api = "responses";
            env_key = omlxApiKeyEnv;
          };
        });
        remarshal = "${pkgs.remarshal}/bin/remarshal";
        jq = "${pkgs.jq}/bin/jq";
      in
      mkIf omlx.codex.enable (lib.hm.dag.entryAfter [ "linkGeneration" ] ''
        codex_config="$HOME/.codex/config.toml"
        existing='{}'
        if [[ -f "$codex_config" && ! -L "$codex_config" ]]; then
          existing=$(${remarshal} -if toml -of json "$codex_config")
        fi
        merged=$(mktemp)
        # modelhub's catalog lists only its own models, and goes away with its module.
        ${jq} --argjson existing "$existing" '($existing | del(.model_catalog_json)) * .' ${settings} \
          | ${remarshal} -if json -of toml > "$merged"
        run mkdir -p "$HOME/.codex"
        run rm -f "$codex_config"
        run mv "$merged" "$codex_config"
      '');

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

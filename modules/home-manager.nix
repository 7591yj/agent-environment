{ self, inputs }:
{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.programs.agent-environment;
  llmAgentPackages = inputs."llm-agents".packages.${pkgs.stdenv.hostPlatform.system};
  piPackage = llmAgentPackages.pi;
  t3code = import ../pkgs/t3code.nix {
    inherit pkgs;
  };
  modernWebGuidanceDir = "${self.sources.modern-web-guidance}/skills/modern-web-guidance";
  modernWebGuidance = pkgs.writeShellScriptBin "modern-web-guidance" ''
    export DISABLE_TELEMETRY=1
    exec ${lib.getExe' pkgs.nodejs-slim "node"} ${modernWebGuidanceDir}/modern-web.mjs "$@"
  '';
  codingAgentPackages = [
    piPackage
    llmAgentPackages."antigravity-cli"
    llmAgentPackages."claude-code"
    llmAgentPackages.codex
    llmAgentPackages.opencode
    t3code.cli
    t3code.desktop
  ];
  piSettings = (builtins.fromJSON (builtins.readFile "${cfg.piConfigPath}/settings.json")) // {
    lastChangelogVersion = piPackage.version;
  };
  piExtensions = pkgs.buildNpmPackage {
    pname = "pi-extensions";
    version = "0.1.0";
    src = "${cfg.piConfigPath}/extensions";
    npmDepsHash = "sha256-/4vuc0WmRzbhltGfwzpH93I92DyCNzbfkja4vacaWSU=";
    npmFlags = [ "--omit=dev" ];
    dontNpmBuild = true;

    installPhase = ''
      runHook preInstall
      mkdir -p "$out"
      cp -LR . "$out"
      runHook postInstall
    '';
  };
in
{
  imports = [ inputs.agent-skills-nix.homeManagerModules.default ];

  options.programs.agent-environment = {
    enable = lib.mkEnableOption "shared coding-agent environment";
    instructionsPath = lib.mkOption {
      type = lib.types.path;
      default = self + /instructions/AGENTS.md;
      description = "Shared global instructions for all coding agents.";
    };
    piConfigPath = lib.mkOption {
      type = lib.types.path;
      default = self + /pi/agent;
      description = "Source directory for the Pi configuration.";
    };
  };

  config = lib.mkIf cfg.enable {
    programs.agent-skills = {
      enable = true;
      sources.local.path = "${self}/skills";
      sources.nix-best-practices = {
        path = inputs.nix-best-practices;
        subdir = ".claude/skills";
        filter.nameRegex = "^nix-best-practices$";
      };
      sources.unslop = {
        path = inputs.unslop;
        subdir = "pstack/skills";
        filter.nameRegex = "^unslop$";
      };
      sources.anthropics = {
        path = inputs.anthropics-skills;
        subdir = "skills";
        filter.nameRegex = "^frontend-design$";
      };
      sources.cloudflare = {
        path = inputs.cloudflare-skills;
        subdir = "skills";
      };
      sources.emilkowalski = {
        path = inputs.emilkowalski-skills;
        subdir = "skills";
      };
      sources.firecrawl = {
        path = inputs.firecrawl-cli;
        subdir = "skills";
      };
      sources.modern-web-guidance = {
        path = self.sources.modern-web-guidance;
        subdir = "skills";
      };

      skills = {
        enableAll = false;
        enable = [
          "nix-best-practices"
          "efficient-builds"
          "run-on-aspen"
          "frontend-design"
          "agents-sdk"
          "cf-cli"
          "cloudflare"
          "durable-objects"
          "workers-best-practices"
          "animate"
          "animation-performance"
          "apple-design"
          "ask-emil"
          "break-ui"
          "choreograph"
          "emil-design-eng"
          "fix-layout-shift"
          "gestures"
          "interrupt-ui"
          "learn-taste"
          "mobile-native"
          "pick-ui-library"
          "prototype"
          "remove-animations"
          "review-animations"
          "write-swift"
          "unslop"
          "firecrawl"
          "firecrawl-developer-index"
          "firecrawl-research-index"
        ];
        explicit = {
          modern-web-guidance = {
            from = "modern-web-guidance";
            transform =
              _:
              let
                original = builtins.readFile "${modernWebGuidanceDir}/SKILL.md";
                sections = builtins.match "(.*)\n## Using npx / pnpx\n.*\n(## Guidelines\n.*)" original;
              in
              lib.replaceStrings
                [ "directly with `npx`" "npx -y modern-web-guidance@latest " ]
                [ "from the Nix environment" "${lib.getExe modernWebGuidance} " ]
                (lib.concatStringsSep "\n" sections);
          };
          background-terminals = {
            from = "local";
            agents = [ "pi" ];
          };
          subagents = {
            from = "local";
            agents = [ "pi" ];
          };
        };
      };

      targets = {
        agents.enable = true;
        antigravity.enable = true;
        claude.enable = true;
        codex.enable = true;
        opencode.enable = true;
        pi.enable = true;
      };
    };

    home.file = {
      ".gemini/config/AGENTS.md" = {
        source = cfg.instructionsPath;
        force = true;
      };
      ".codex/AGENTS.md" = {
        source = cfg.instructionsPath;
        force = true;
      };
      ".claude/CLAUDE.md" = {
        source = cfg.instructionsPath;
        force = true;
      };
      ".pi/agent/AGENTS.md" = {
        source = cfg.instructionsPath;
        force = true;
      };
      ".pi/agent/settings.json" = {
        text = builtins.toJSON piSettings;
        force = true;
      };
      ".pi/agent/extensions" = {
        source = piExtensions;
        force = true;
      };
      ".pi/agent/themes" = {
        source = "${cfg.piConfigPath}/themes";
        force = true;
      };
    };

    xdg.configFile."opencode/AGENTS.md" = {
      source = cfg.instructionsPath;
      force = true;
    };

    home.packages = codingAgentPackages ++ [
      pkgs.firecrawl-cli
      modernWebGuidance
    ];

    home.activation.claudeAttribution = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
      run ${pkgs.writeShellScript "claude-attribution" ''
        set -eu
        settingsDir="${config.home.homeDirectory}/.claude"
        settingsFile="$settingsDir/settings.json"
        mkdir -p "$settingsDir"
        temporaryFile=$(mktemp "$settingsDir/settings.json.XXXXXX")
        trap 'rm -f "$temporaryFile"' EXIT

        if [ -f "$settingsFile" ]; then
          inputFile="$settingsFile"
        else
          inputFile=/dev/null
        fi

        ${lib.getExe pkgs.jq} -s '
          (.[0] // {}) * {
            attribution: {commit: "", pr: "", sessionUrl: false}
          }
        ' "$inputFile" > "$temporaryFile"
        mv "$temporaryFile" "$settingsFile"
      ''}
    '';

    home.sessionVariables = {
      FIRECRAWL_NO_UPDATE_CHECK = "1";
      WRANGLER_NO_SKILLS_UPDATE_PROMPTS = "true";
    };
  };
}

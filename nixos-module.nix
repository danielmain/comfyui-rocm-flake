{ config, lib, pkgs, ... }:

with lib;

let
  cfg = config.services.comfyui-rocm;

  # Check if ROCm is available on the system
  hasAmdGpu = config.hardware ? amdgpu ||
              builtins.any (driver: driver == "amdgpu") config.services.xserver.videoDrivers;

  comfyui-pkg = cfg.package;

in {
  options.services.comfyui-rocm = {
    enable = mkEnableOption "ComfyUI with AMD ROCm support";

    package = mkOption {
      type = types.package;
      default = pkgs.comfyui-rocm or (throw "comfyui-rocm package not available. Add the flake overlay.");
      description = "ComfyUI package to use";
    };

    user = mkOption {
      type = types.str;
      default = "comfyui";
      description = "User account under which ComfyUI runs";
    };

    group = mkOption {
      type = types.str;
      default = "comfyui";
      description = "Group account under which ComfyUI runs";
    };

    dataDir = mkOption {
      type = types.path;
      default = "/var/lib/comfyui";
      description = "Directory where ComfyUI stores its data";
    };

    modelsDir = mkOption {
      type = types.path;
      default = "${cfg.dataDir}/models";
      description = "Directory where ComfyUI models are stored";
    };

    outputDir = mkOption {
      type = types.path;
      default = "${cfg.dataDir}/output";
      description = "Directory where ComfyUI outputs are stored";
    };

    host = mkOption {
      type = types.str;
      default = "127.0.0.1";
      description = "Host address to bind to";
    };

    port = mkOption {
      type = types.port;
      default = 8188;
      description = "Port to bind to";
    };

    openFirewall = mkOption {
      type = types.bool;
      default = false;
      description = "Whether to open the firewall for ComfyUI";
    };

    environmentVariables = mkOption {
      type = types.attrsOf types.str;
      default = {};
      description = "Additional environment variables for ComfyUI";
    };

    useDocker = mkOption {
      type = types.bool;
      default = true;
      description = "Whether to run ComfyUI in Docker container";
    };

    gpuDevices = mkOption {
      type = types.listOf types.str;
      default = [ "/dev/dri" "/dev/kfd" ];
      description = "GPU device files to expose to Docker container";
    };
  };

  config = mkIf cfg.enable {
    # Warn if ROCm not properly configured
    warnings = lib.optional (!hasAmdGpu)
      "ComfyUI ROCm service enabled but no AMD GPU detected. Performance may be limited.";

    # Ensure required hardware support
    hardware.graphics.enable = mkDefault true;

    # Enable Docker if using containerized approach
    virtualisation.docker.enable = mkIf cfg.useDocker true;

    # User and group creation
    users.users = mkIf (cfg.user == "comfyui") {
      comfyui = {
        isSystemUser = true;
        group = cfg.group;
        extraGroups = [ "video" "render" ] ++ lib.optional cfg.useDocker "docker";
        home = cfg.dataDir;
        createHome = true;
      };
    };

    users.groups = mkIf (cfg.group == "comfyui") {
      comfyui = {};
    };

    # Firewall configuration
    networking.firewall.allowedTCPPorts = mkIf cfg.openFirewall [ cfg.port ];

    # Create necessary directories and ROCm symlink (COMBINED into one systemd.tmpfiles.rules)
    systemd.tmpfiles.rules = [
      "d '${cfg.dataDir}' 0755 ${cfg.user} ${cfg.group} -"
      "d '${cfg.modelsDir}' 0755 ${cfg.user} ${cfg.group} -"
      "d '${cfg.modelsDir}/checkpoints' 0755 ${cfg.user} ${cfg.group} -"
      "d '${cfg.outputDir}' 0755 ${cfg.user} ${cfg.group} -"
    ] ++ lib.optionals hasAmdGpu [
      "L+ /opt/rocm - - - - ${pkgs.rocmPackages.clr}"
    ];

    # System service (native approach)
    systemd.services.comfyui-rocm = mkIf (!cfg.useDocker) {
      description = "ComfyUI with ROCm support";
      after = [ "network.target" ];
      wantedBy = [ "multi-user.target" ];

      environment = {
        HSA_OVERRIDE_GFX_VERSION = mkIf hasAmdGpu "11.0.0";
        HIP_VISIBLE_DEVICES = mkIf hasAmdGpu "0";
      } // cfg.environmentVariables;

      serviceConfig = {
        Type = "simple";
        User = cfg.user;
        Group = cfg.group;
        WorkingDirectory = cfg.dataDir;
        ExecStart = "${comfyui-pkg}/bin/comfyui-rocm --listen ${cfg.host} --port ${toString cfg.port}";
        Restart = "always";
        RestartSec = "10";

        # Security hardening
        NoNewPrivileges = true;
        ProtectSystem = "strict";
        ProtectHome = true;
        ReadWritePaths = [ cfg.dataDir ];
        PrivateDevices = false; # Need GPU access
        DeviceAllow = mkIf hasAmdGpu [
          "/dev/dri rw"
          "/dev/kfd rw"
        ];
      };
    };

    # Docker service
    systemd.services.comfyui-rocm-docker = mkIf cfg.useDocker {
      description = "ComfyUI ROCm Docker Container";
      after = [ "docker.service" ];
      requires = [ "docker.service" ];
      wantedBy = [ "multi-user.target" ];

      serviceConfig = {
        Type = "forking";
        User = cfg.user;
        Group = cfg.group;
        ExecStart = pkgs.writeShellScript "comfyui-docker-start" ''
          ${pkgs.docker}/bin/docker run -d \
            --name comfyui-rocm \
            --restart unless-stopped \
            --network host \
            ${lib.concatMapStringsSep " " (dev: "--device ${dev}") cfg.gpuDevices} \
            --group-add video \
            --group-add render \
            -v "${cfg.modelsDir}:/lib/comfyui/models" \
            -v "${cfg.outputDir}:/lib/comfyui/output" \
            ${lib.concatMapStringsSep " " (name: value: "-e ${name}=${value}")
              (cfg.environmentVariables // lib.optionalAttrs hasAmdGpu {
                HSA_OVERRIDE_GFX_VERSION = "11.0.0";
                HIP_VISIBLE_DEVICES = "0";
              })} \
            comfyui-rocm:latest
        '';
        ExecStop = "${pkgs.docker}/bin/docker stop comfyui-rocm";
        ExecReload = "${pkgs.docker}/bin/docker restart comfyui-rocm";
      };
    };

    # Package availability
    environment.systemPackages = [ comfyui-pkg ];
  };
}

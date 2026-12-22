# Work MacBook tools, aliases and workspace identity.
{
  config,
  lib,
  pkgs,
  ...
}:
{
  home.packages = with pkgs; [ azure-cli ];

  # ── Directory shortcuts (work-specific) ──────────────────────────────────
  home.shellAliases = {
    work = "cd ~/workspace/checkpoint";
    personal = "cd ~/workspace/personal";
    apollo = "cd ~/workspace/checkpoint/apollo";
  };

  programs.zsh.initContent = lib.mkOrder 980 (builtins.readFile ./lab.zsh);

  programs.ssh = {
    enable = true;

    settings = {
      "dev-som" = {
        HostName = "dev-som.checkpoint-device.com";
        User = "root";
      };
      "dev-ab" = {
        HostName = "dev-ab.checkpoint-device.com";
        User = "root";
      };
      # Interactive use: `ssh pool -t zsh -l`. No RemoteCommand, so scp and
      # `ssh pool <cmd>` keep working.
      "pool" = {
        HostName = "pool.checkpoint-service.com";
        User = "root";
      };
      # Not in DNS, so address it by IP.
      "arm64-github-runner" = {
        HostName = "172.174.200.195";
        User = "service";
      };
    };

    includes = [
      ''"${config.home.homeDirectory}/Library/Application Support/NVIDIA/Sync/config/ssh_config"''
    ];
  };

  # ── Personal git identity for ~/workspace/personal/ repos ───────────────
  programs.git.includes = [
    {
      condition = "gitdir:~/workspace/personal/";
      contents.user.email = "RobertDeRose@users.noreply.github.com";
    }
  ];
}

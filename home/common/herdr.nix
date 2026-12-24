# Herdr terminal multiplexer for AI agents.
{
  programs.herdr = {
    enable = true;
    # Merge into a writable config.toml so herdr can keep saving its own settings.
    mutableSettings = true;
    settings.onboarding = false;
  };
}

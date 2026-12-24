# Commit signing and pagers for interactive use on macOS.
{
  programs.git.settings = {
    commit.gpgsign = true;
    core.pager = "bat -l gitlog -p";
    pager = {
      diff = "hunk pager";
      show = "hunk pager";
    };
  };
}

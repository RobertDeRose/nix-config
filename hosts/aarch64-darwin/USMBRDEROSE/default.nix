{ darwinHost, workMac, ... }:
{
  imports = [
    (import darwinHost ./.)
    workMac
  ];
}

# Interpreter for the activation helpers and the regression tests that run them.
{ python3 }: python3.withPackages (p: [ p.tomlkit ])

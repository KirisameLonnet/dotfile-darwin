{ nixpkgsSource, nixpkgsRevision }:
final: prev:
{
  # Home Manager leaves nixpkgs' generic module declarations as store paths.
  # Link to their locked source revision before nixosOptionsDoc discards JSON
  # string context, so documentation needs no dependency on the source tree.
  nixosOptionsDoc = args:
    prev.nixosOptionsDoc (args // {
      transformOptions = option:
        let
          transformed = (args.transformOptions or prev.lib.id) option;
          prefix = "${builtins.unsafeDiscardStringContext nixpkgsSource}/";
        in
        transformed // {
          declarations = map (declaration:
            if (prev.lib.isString declaration || prev.lib.isPath declaration)
              && prev.lib.hasPrefix prefix (toString declaration) then
              let
                relative = prev.lib.removePrefix prefix (toString declaration);
              in {
                url = "https://github.com/NixOS/nixpkgs/blob/${nixpkgsRevision}/${relative}";
                name = "<nixpkgs/${relative}>";
              }
            else declaration
          ) transformed.declarations;
        };
    });
}

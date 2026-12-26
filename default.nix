{
  lib,
  melpaBuild,
}:
melpaBuild {
  pname = "nix-converter-transient";
  version = "1.0.0";

  src = ./.;

  meta = {
    homepage = "https://github.com/theobori/nix-converter-transient.el";
    description = "A Emacs conversion tool based on nix-converter";
    license = lib.licenses.gpl3Plus;
    maintainers = with lib.maintainers; [ theobori ];
  };
}

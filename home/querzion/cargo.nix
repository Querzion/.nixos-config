{ ... }:

{
  # cargo-generate favorites: `cargo generate <name> --name my-project`.
  # The cargo-generate binary itself is installed system-wide in
  # hosts/*/app-packages/development.nix. Add more [favorites.*] blocks here.
  home.file.".cargo/cargo-generate.toml".text = ''
    [favorites.leptos-axum]
    description = "Leptos + Axum full-stack starter"
    git = "https://github.com/leptos-rs/start-axum"
  '';
}

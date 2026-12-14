{ config, pkgs, ... }:
let
  # Combine the SDKs (8, 9, 10, 11) into a single derivation that contains all of them.
  # `combinePackages` already puts every `bin/` directory on $PATH.
  dotnetSdks = with pkgs.dotnetCorePackages;
    combinePackages [ sdk_8_0 sdk_9_0 sdk_10_0 sdk_11_0 ];
in
{
  ####################
  # System Packages  #
  ####################
  environment.systemPackages = with pkgs; [
    # Editors & IDEs

    # USE THE SCRIPT FOR THESE THREE!
    #rider
    #rust-rover
    #webstorm

    android-studio
    android-tools
    jdk

    vscode
    # .NET
    dotnetSdks
    # Rust
    rustup
    # Native build deps commonly needed by crates (openssl-sys, bindgen, cc-rs/cmake)
    pkg-config
    openssl
    openssl.dev
    cmake
    clang
    llvmPackages.libclang
    # Rust web (WASM frontends: Leptos / Yew / Dioxus)
    trunk
    wasm-bindgen-cli
    wasm-pack
    binaryen
    dart-sass
    cargo-leptos
    dioxus-cli
    # Rust backend (databases, migrations)
    sqlx-cli
    diesel-cli
    sqlite
    postgresql
    # Rust desktop apps (Tauri)
    cargo-tauri
    # Rust workflow
    cargo-generate
    cargo-watch
    cargo-nextest
    cargo-edit
    cargo-audit
    bacon
    mold
    # Node
    nodejs
    npm-check
    # Python
    python3
    python3Packages.pip
    # Git
    git
    gh
    lazygit
    # Build tools
    gnumake
    gcc
    # API tools
    postman
    insomnia
    # Docker
    docker
    docker-compose
  ];

  # Lets prebuilt, non-Nix binaries run (JetBrains IDEs installed by
  # scripts/install-jetbrains-ides.sh, downloaded tools, etc.).
  programs.nix-ld.enable = true;

  # Install .NET templates for the real user, at *activation* time — not as a
  # build-time derivation like before. `dotnet new install` needs to reach
  # NuGet, and Nix build sandboxes have no network access, so that could
  # never succeed as a derivation on a machine that doesn't already have it
  # cached. Activation scripts run on the live, already-built system (with
  # real network), so this is the correct place for it. Templates land in
  # querzion's own ~/.templateengine, not "system-wide" (dotnet templates
  # are always per-user, regardless of who runs the install).
  system.activationScripts.dotnet-templates = {
    text = ''
      echo "Ensuring .NET templates are installed for querzion..."
      ${pkgs.util-linux}/bin/runuser -l querzion -c '
        export PATH="${dotnetSdks}/bin:$PATH"
        dotnet new install "Umbraco.Templates" || true
        dotnet new install "Avalonia.Templates" || true
        dotnet new install "DotVVM.Templates" || true
        dotnet new install "Popov1024.HttpApi.Template.CSharp" || true
        dotnet new install "Robell.AksApi.Template" || true
        dotnet new install "GatewayProgrammingSchool.xUnit.CSharp" || true
        dotnet new install "eisk.webapi" || true
      ' || true
    '';
    deps = [ "users" ];
  };

  # Same idea for Rust: rustup alone ships no toolchain. On first run this
  # installs stable; every run it makes sure the components and targets we
  # rely on are present. All checks are offline, so rebuilds don't hit the
  # network once everything is in place, and the toolchain is never bumped
  # silently. Update manually with `rustup update`.
  system.activationScripts.rust-toolchain = {
    text = ''
      echo "Ensuring a Rust toolchain is installed for querzion..."
      ${pkgs.util-linux}/bin/runuser -l querzion -c '
        export PATH="${pkgs.rustup}/bin:$PATH"
        if ! rustup show active-toolchain >/dev/null 2>&1; then
          rustup default stable || true
        fi
        for c in rust-src rust-analyzer clippy rustfmt; do
          rustup component list --installed 2>/dev/null | grep -q "^$c" \
            || rustup component add "$c" || true
        done
        # WASM target for Rust web frontends
        rustup target list --installed 2>/dev/null | grep -q "^wasm32-unknown-unknown$" \
          || rustup target add wasm32-unknown-unknown || true
      ' || true
    '';
    deps = [ "users" ];
  };

  # Auto-load per-project dev shells (flake.nix / .envrc with `use flake`).
  # This is where native libs for GUI apps (Tauri, egui, Bevy) should live.
  programs.direnv = {
    enable = true;
    nix-direnv.enable = true;
  };

  ####################
  # Environment Vars #
  ####################
  environment.sessionVariables = {
    # Point at the *combined* SDK derivation, not a single version — this is
    # what makes `dotnet --list-sdks` show 8/9/10/11 together.
    DOTNET_ROOT = "${dotnetSdks}";
    # NOTE: deliberately NOT setting sessionVariables.PATH here. Those
    # entries get prepended ahead of everything else, including dotnetSdks
    # itself (already on PATH via environment.systemPackages) — so it was
    # shadowing the combined multi-SDK dotnet with a single, standalone
    # SDK's own binary every time.

    # Rust native-dependency discovery
    LIBCLANG_PATH = "${pkgs.llvmPackages.libclang.lib}/lib";
    PKG_CONFIG_PATH = "${pkgs.openssl.dev}/lib/pkgconfig";
  };

  # Put `cargo install`ed binaries on PATH. Done via extraInit (appends to the
  # login environment) instead of sessionVariables.PATH, for the reason above.
  environment.extraInit = ''
    export PATH="$HOME/.cargo/bin:$PATH"
  '';

  # Docker daemon
  virtualisation.docker.enable = true;
}

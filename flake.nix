{
  description = "sqlx-cloudflare - sqlx drivers for Cloudflare Workers.";

  nixConfig = {
    extra-substituters = [ "https://ralch.cachix.org" ];
    extra-trusted-public-keys = [ "ralch.cachix.org-1:ti5RSqCJwd+VIv7dlxJEAVD98KIJDLxj1yJY+S80Q3A=" ];
  };

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixpkgs-unstable";
    flake-utils.url = "github:numtide/flake-utils";
    rust-overlay = {
      url = "github:oxalica/rust-overlay";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs =
    {
      nixpkgs,
      flake-utils,
      rust-overlay,
      ...
    }:
    flake-utils.lib.eachDefaultSystem (
      system:
      let
        pkgs = import nixpkgs {
          inherit system;
          overlays = [ (import rust-overlay) ];
        };

        # From rust-toolchain.toml, so the shell and a plain `cargo` outside it
        # are the same compiler -- and, as importantly, so the shell gets the
        # wasm32-unknown-unknown target that file names. nixpkgs' own Rust has
        # no `core` for it, and every wasm build would fail with "can't find
        # crate for `core`".
        rust-toolchain = pkgs.rust-bin.fromRustupToolchainFile ./rust-toolchain.toml;
      in
      {
        devShells.default = pkgs.mkShell {
          name = "sqlx-cloudflare";

          packages = [
            rust-toolchain
            # The integration tests: `worker-build` turns the test Worker into
            # a wasm module and its JavaScript shim, and `wrangler dev --local`
            # serves it against a local D1 -- no Cloudflare account involved.
            # worker-build must match the `worker` the Workers use, and refuses
            # a newer one: nixpkgs has 0.8.7, we are on `worker` 0.9. Drop the
            # override once nixpkgs catches up.
            #
            # nixpkgs builds the -sys crates against system libraries, and
            # zstd-sys finds no libzstd; let it build its own instead.
            (pkgs.worker-build.overrideAttrs (old: rec {
              version = "0.9.0";
              src = pkgs.fetchFromGitHub {
                owner = "cloudflare";
                repo = "workers-rs";
                tag = "v${version}";
                hash = "sha256-zmeQp7db2rwfECp9p5NthKvzsZFnQPFO+eueIhFsIwE=";
                fetchSubmodules = true;
              };
              cargoDeps = pkgs.rustPlatform.fetchCargoVendor {
                inherit src;
                name = "worker-build-${version}-vendor";
                hash = "sha256-EbRwSrxRys2EcDfB88apmH5Rm0NUWLKtmGPS77fAhpI=";
              };
              dontCargoUseSystemLibs = true;
            }))
            pkgs.wrangler
            pkgs.nodejs
          ];
        };
      }
    );
}

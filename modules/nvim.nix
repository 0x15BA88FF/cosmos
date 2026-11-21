{ mkFeature, ... }@args:
mkFeature args {
  name = "nvim";
  system = _: {
    environment.variables.EDITOR = "nvim";
  };
  user =
    { pkgs, lib, ... }:
    let
      nvimPlugins = with pkgs.vimPlugins; [
        luasnip
        vimtex
        undotree
        oil-nvim
        cord-nvim
        blink-cmp
        mini-nvim
        lualine-nvim
        conform-nvim
        plenary-nvim
        gitsigns-nvim
        nvim-autopairs
        telescope-nvim
        nvim-web-devicons
        nvim-colorizer-lua
        oil-git-status-nvim
        render-markdown-nvim

        nvim-treesitter
        nvim-treesitter.grammarPlugins.c
        nvim-treesitter.grammarPlugins.go
        nvim-treesitter.grammarPlugins.lua
        nvim-treesitter.grammarPlugins.vim
        nvim-treesitter.grammarPlugins.nix
        nvim-treesitter.grammarPlugins.query
        nvim-treesitter.grammarPlugins.gomod
        nvim-treesitter.grammarPlugins.gosum
        nvim-treesitter.grammarPlugins.vimdoc
        nvim-treesitter.grammarPlugins.gowork
        nvim-treesitter.grammarPlugins.python
        nvim-treesitter.grammarPlugins.markdown
        nvim-treesitter.grammarPlugins.markdown_inline
      ];

      nvimWrapped = pkgs.writeShellScriptBin "nvim" ''
        exec ${pkgs.neovim-unwrapped}/bin/nvim \
          --cmd "set runtimepath^=${lib.concatStringsSep "," nvimPlugins}" \
          --cmd "let g:nixvim_snippets = '${../files/nvim/snippets}'" \
          -u ${../files/nvim/init.lua} "$@"
      '';
    in
    {
      packages = with pkgs; [
        nil
        cargo
        rustc
        gopls
        pyright
        nvimWrapped
        rust-analyzer
        lua-language-server
        svelte-language-server
        typescript-language-server

        black
        shfmt
        stylua
        nixfmt
        gofumpt
        gotools
        prettier
        clang-tools
        shellcheck
        shellharden

        gcc
        ripgrep
      ];
      files = {
        ".config/nvim/init.lua" = ../files/nvim/init.lua;
        ".config/nvim/snippets/tex.lua" = ../files/nvim/snippets/tex.lua;
      };
    };
}

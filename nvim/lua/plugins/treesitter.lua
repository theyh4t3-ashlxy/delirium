return {
    "nvim-treesitter/nvim-treesitter",
    branch = "master",
    lazy = false,
    build = ":TSUpdate",
    config = function()
        local ok, configs = pcall(require, "nvim-treesitter.configs")
        if not ok then
            return
        end

        local has_compiler = vim.fn.executable("cc") == 1
            or vim.fn.executable("gcc") == 1
            or vim.fn.executable("clang") == 1
            or vim.fn.executable("zig") == 1

        configs.setup({
            highlight = { enable = true },
            indent = { enable = true },
            ensure_installed = has_compiler and {
                "lua",
                "nix",
                "python",
                "bash",
                "markdown",
                "markdown_inline",
                "json",
                "toml",
            } or {},
            auto_install = has_compiler,
        })

        -- neovim 0.13 removed legacy all=false from query predicates/directives, so match[id] is always TSNode[]
        if vim.fn.has("nvim-0.13") == 1 then
            pcall(require, "nvim-treesitter.query_predicates")
            local query = vim.treesitter.query
            local html_types = {
                importmap = "json",
                module = "javascript",
                ["application/ecmascript"] = "javascript",
                ["text/ecmascript"] = "javascript",
            }
            local info_aliases = {
                ex = "elixir",
                pl = "perl",
                sh = "bash",
                uxn = "uxntal",
                ts = "typescript",
            }
            local function first_node(match, id)
                local node = match[id]
                if type(node) == "table" then
                    return node[1]
                end
                return node
            end

            query.add_predicate("nth?", function(match, _, _, pred)
                local node = first_node(match, pred[2])
                local n = tonumber(pred[3])
                if node and n and node:parent() and node:parent():named_child_count() > n then
                    return node:parent():named_child(n) == node
                end
                return false
            end, { force = true })

            query.add_predicate("is?", function(match, _, bufnr, pred)
                local node = first_node(match, pred[2])
                if not node then
                    return true
                end
                local locals = require("nvim-treesitter.locals")
                local _, _, kind = locals.find_definition(node, bufnr)
                return vim.tbl_contains({ unpack(pred, 3) }, kind)
            end, { force = true })

            query.add_predicate("kind-eq?", function(match, _, _, pred)
                local node = first_node(match, pred[2])
                if not node then
                    return true
                end
                return vim.tbl_contains({ unpack(pred, 3) }, node:type())
            end, { force = true })

            query.add_directive("set-lang-from-mimetype!", function(match, _, bufnr, pred, metadata)
                local node = first_node(match, pred[2])
                if not node then
                    return
                end
                local val = vim.treesitter.get_node_text(node, bufnr)
                local configured = html_types[val]
                if configured then
                    metadata["injection.language"] = configured
                else
                    local parts = vim.split(val, "/", {})
                    metadata["injection.language"] = parts[#parts]
                end
            end, { force = true })

            query.add_directive("set-lang-from-info-string!", function(match, _, bufnr, pred, metadata)
                local node = first_node(match, pred[2])
                if not node then
                    return
                end
                local alias = vim.treesitter.get_node_text(node, bufnr):lower()
                metadata["injection.language"] = vim.filetype.match({ filename = "a." .. alias })
                    or info_aliases[alias]
                    or alias
            end, { force = true })

            query.add_directive("downcase!", function(match, _, bufnr, pred, metadata)
                local id = pred[2]
                local node = first_node(match, id)
                if not node then
                    return
                end
                local text = vim.treesitter.get_node_text(node, bufnr, { metadata = metadata[id] }) or ""
                metadata[id] = metadata[id] or {}
                metadata[id].text = string.lower(text)
            end, { force = true })
        end
    end,
}

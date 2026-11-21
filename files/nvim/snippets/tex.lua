-- LaTeX snippets for LuaSnip, loaded via from_lua.
-- The math triggers are prefixed with a captured non-word character
-- so they don't fire inside ordinary words (e.g. "off", "different").
-- See Gilles Castel's workflow for the full math-zone-conditioned setup:
-- https://castel.dev/post/lecture-notes-1/

local ls = require("luasnip")
local s = ls.snippet
local i = ls.insert_node
local t = ls.text_node
local f = ls.function_node

-- Autosnippet with a word-boundary: emits whatever non-word character
-- preceded the trigger, then expands.
local math_snippet = function(trig, nodes)
    return s({
        trig = "(%A)(" .. trig .. ")",
        regTrig = true,
        wordTrig = false,
        snippetType = "autosnippet",
        desc = trig,
    }, vim.list_extend({
        f(function(_, snip)
            return snip.captures[1]
        end, {}),
    }, nodes))
end

return {
    -- inline math: mk -> $...$
    s({ trig = "mk", snippetType = "autosnippet", wordTrig = true, desc = "inline math" }, {
        t("$"),
        i(1),
        t("$"),
    }),

    -- display math: dm -> \[...\]
    s({ trig = "dm", snippetType = "autosnippet", wordTrig = true, desc = "display math" }, {
        t({ "\\[", "\t" }),
        i(1),
        t({ "", "\\]" }),
    }),

    math_snippet("ff", { t("\\frac{"), i(1), t("}{"), i(2), t("}") }),
    math_snippet("sr", { t("\\sqrt{"), i(1), t("}") }),
    math_snippet("sq", { t("^{2}") }),
    math_snippet("cb", { t("^{3}") }),
    math_snippet("td", { t("^{"), i(1), t("}") }),
    math_snippet("sb", { t("_{"), i(1), t("}") }),
    math_snippet("rd", { t("^{("), i(1), t(")}") }),
}

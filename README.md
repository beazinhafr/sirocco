<div align="center">

# Sirocco UI

**Biblioteca de UI para Roblox (Luau), em um único arquivo.**
Vidro translúcido, animações suaves e uma API simples.

Port do menu *Sirocco* (design por typex), com camada de compatibilidade com a API do Obsidian.

</div>

---

## Carregar

```lua
local Sirocco = loadstring(game:HttpGet("https://raw.githubusercontent.com/beazinhafr/sirocco/main/Sirocco_UI.lua"))()
```

## Exemplo rápido

```lua
local Sirocco = loadstring(game:HttpGet("https://raw.githubusercontent.com/beazinhafr/sirocco/main/Sirocco_UI.lua"))()

local win = Sirocco.new({ name = "sirocco", accentFrom = 4 })

local tab  = win:Tab("Combat", "target")
local card = tab:Card("Aimbot", "Aim assist settings", { toggle = true, default = true, side = "left" })

card:Keybind("Aim key", { default = Enum.UserInputType.MouseButton2, mode = "Hold" })
card:Slider("FOV size", { min = 10, max = 500, default = 120, step = 5, format = "%.0f px" })
card:Checkbox("Show FOV", { default = true, color = Color3.fromRGB(246, 192, 106) })
card:Dropdown("Target part", { items = { "Head", "Torso", "Random" }, default = "Head" })
card:Button("Reset", function() print("reset") end)

win:ConfigsTab() -- aba para salvar/carregar configs
```

A tecla padrão para abrir/fechar o menu é **Insert** (dá pra trocar na aba Interface).

---

## Janela

```lua
local win = Sirocco.new({
    name = "sirocco",      -- texto do logo no topo
    accentFrom = 4,        -- a partir de qual letra o nome usa a cor de destaque
    accent = Color3.fromRGB(246, 192, 106),
    opacity = 72,          -- opacidade do vidro (40 a 100)
    menuKey = Enum.KeyCode.Insert,
})
```

| Método | O que faz |
|---|---|
| `win:Tab(nome, icone)` | Cria uma aba no trilho lateral |
| `win:ConfigsTab()` | Cria a aba Configs (salvar, carregar, renomear, duplicar, apagar, auto-save) |
| `win:Notify(texto)` | Mostra um aviso rápido no topo |
| `win:SetOpen(bool)` | Abre ou fecha o menu |
| `win:SetAccent(Color3)` | Troca a cor de destaque, com animação |
| `win:SetOpacity(n)` | Troca a opacidade do vidro |
| `win:SetScale(n)` | Escala da interface (0.5 a 2) |
| `win:Unload()` | Remove a UI e desconecta tudo |

**Ícones de aba disponíveis:** `target`, `eye`, `user`, `settings`, `footprints`, `volleyball`, `configs`. Qualquer outro nome usa a primeira letra da aba como ícone.

## Cards

```lua
local card = tab:Card("Título", "Descrição", {
    side = "left",     -- "left" ou "right" (sem isso, alterna sozinho)
    toggle = true,     -- mostra o interruptor no cabeçalho
    default = true,    -- estado inicial do interruptor
    flag = "meu_card", -- id usado nas configs
    callback = function(enabled) end,
})
```

Quando o interruptor é desligado, o conteúdo do card recolhe.

## Controles

Todos aceitam `flag` (id para salvar em config) e `callback`. Todos retornam um objeto com `:Get()` e `:Set(valor)`.

| Controle | Opções principais | Callback recebe |
|---|---|---|
| `card:Checkbox(texto, o)` | `default`, `color`, `colorAlpha` | `(valor, cor, alpha)` |
| `card:Slider(texto, o)` | `min`, `max`, `default`, `step`, `format` | `(valor)` |
| `card:Keybind(texto, o)` | `default` (Enum), `mode` (`Hold`/`Toggle`/`Always`), `sync`, `stateless` | `(ativo, tecla)` |
| `card:Dropdown(texto, o)` | `items`, `default` (número ou nome) | `(indice, nome)` |
| `card:MultiDropdown(texto, o)` | `items`, `default` | `(tabela)` |
| `card:Color(texto, o)` | `default`, `alpha`, `opacity` (barra de alpha) | `(cor, alpha)` |
| `card:Segment(texto, o)` | `items`, `default` | `(indice, nome)` |
| `card:Input(texto, o)` | `default`, `placeholder`, `numeric` | `(texto)` |
| `card:Button(texto, fn)` | | |
| `card:Label(texto)`, `card:Divider()`, `card:Image(o)`, `card:Viewport(o)` | | |

Clique direito na tecla de um Keybind abre o menu de modo (Hold, Toggle, Always). Backspace ou Delete limpam a tecla.

## Configs

Todo controle com `flag` entra na config automaticamente. As configs são salvas em `workspace/Sirocco/configs/*.json`. Se o executor não tiver acesso a arquivos, elas ficam só na memória da sessão.

```lua
local data = win:CaptureConfig()  -- tabela com o estado atual
win:ApplyConfig(data)             -- aplica uma tabela salva
```

## Compatível com Obsidian

Scripts feitos para a API do Obsidian rodam na Sirocco sem reescrever a UI:

```lua
local Library = Sirocco.Obsidian()
local Options, Toggles = Library.Options, Library.Toggles

local Window = Library:CreateWindow({ Title = "meu hub" })
local Tab    = Window:AddTab("Main", "target")
local Group  = Tab:AddLeftGroupbox("Aimbot")

Group:AddToggle("AimEnabled", { Text = "Enabled", Default = false })
Group:AddSlider("AimFov", { Text = "FOV", Min = 10, Max = 500, Default = 120, Rounding = 0 })

Toggles.AimEnabled:OnChanged(function(v) print(v) end)
print(Options.AimFov.Value)
```

Suportados: `AddToggle` (com `AddKeyPicker` e `AddColorPicker`), `AddSlider`, `AddDropdown`, `AddInput`, `AddButton`, `AddLabel`, `AddDivider`, `AddImage`, `AddViewport`, `Library:Notify`, `Library:Unload`.

## Requisitos

- Executor com `loadstring` e `game:HttpGet`.
- `writefile` e `getcustomasset` para os ícones (sem eles, usa letras no lugar).
- `readfile`, `listfiles` e `makefolder` para salvar configs em arquivo.

## Créditos

Design original do menu Sirocco por **typex**. Port para Luau neste repositório.

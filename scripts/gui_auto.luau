--[[
    PurpleFarm GUI  —  painel de toggles (Luna Interface Suite, tema preto + roxo)
    ---------------------------------------------------------------------------
    Controla os scripts que já estão rodando no cliente:
      * Auto Ataque (pets)   -> getgenv().AutoAtaquePets  (tecla X)
      * Auto Click           -> getgenv().AutoClickRapido (tecla C)
      * Raio do auto ataque  -> AutoAtaquePets.config.Raio
      * Círculo da área      -> AutoAtaquePets.config.MostrarCirculo
      * Ação Boss (ATAQUE)   -> AutoAtaquePets.config.UsarAcaoBoss
      * Destacar alvo        -> AutoAtaquePets.config.DestacarAlvo

    Os toggles ficam sincronizados com as teclas X / C (se você desligar pela tecla,
    o botão do painel também muda).

    Tecla SHIFT DIREITO -> minimiza o painel (barra fina) / restaura.
    Abas: "Farm" (auto farm) e "Trial" (aba reservada para o Auto Trial).
]]

local genv = (typeof(getgenv) == "function" and getgenv()) or _G
if genv.AutoGui and type(genv.AutoGui.destroy) == "function" then
	pcall(genv.AutoGui.destroy) -- encerra o painel anterior, se existir
end

local LocalPlayer = game:GetService("Players").LocalPlayer

genv.ConfirmLuna = true -- pula o aviso de biblioteca descontinuada

local URL_LUNA = "https://raw.githubusercontent.com/Nebula-Softworks/Luna-Interface-Suite/master/source.lua"
local okLoad, Luna = pcall(function()
	return loadstring(game:HttpGet(URL_LUNA, true))()
end)
if not okLoad or not Luna then
	warn("[PurpleFarm] Falha ao carregar a Luna: " .. tostring(Luna))
	return
end

-- Tema: fundo escuro/preto da Luna + gradiente roxo nos destaques
Luna.ThemeGradient = ColorSequence.new({
	ColorSequenceKeypoint.new(0.00, Color3.fromRGB(178, 104, 255)),
	ColorSequenceKeypoint.new(0.50, Color3.fromRGB(128, 58, 238)),
	ColorSequenceKeypoint.new(1.00, Color3.fromRGB(214, 160, 255)),
})

local Window = Luna:CreateWindow({
	Name = "OG FARM",
	Subtitle = "Version 1.0.1",
	LogoID = "6031360365", -- auto_awesome (brilho roxo no topo, clicável para recolher a barra lateral)
	LoadingEnabled = false,
	ConfigSettings = { ConfigFolder = "PurpleFarm" },
	KeySystem = false,
})

-- Ícones "Custom" (rbxassetid://<id>): os ícones Material antigos da Luna quebram
-- alguns (ex.: hourglass_full não carrega). Estes carregam confirmado no cliente.
local Tab = Window:CreateTab({
	Name = "Farm",
	Icon = "6034287525", -- whatshot (chama) — auto farm
	ImageSource = "Custom",
	ShowTitle = true,
})

--[[ ===================== MINIMIZAR NO SHIFT DIREITO =====================
    RightShift -> minimiza o painel (vira uma barra fina no topo) / restaura.
    Se o painel for fechado no X, o RightShift também traz ele de volta
    (Window.Bind = RightShift, o Luna reabre pelo bind dele).            ]]

local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local TECLA_MINIMIZAR = Enum.KeyCode.RightShift
Window.Bind = TECLA_MINIMIZAR

local minimizado = false

-- A janela da Luna fica dentro do gethui() (ScreenGui "Luna UI" > SmartWindow).
local function acharJanelaLuna()
	local raizes = {}
	if typeof(gethui) == "function" then
		local ok, h = pcall(gethui)
		if ok and h then
			table.insert(raizes, h)
		end
	end
	local okCore, core = pcall(function()
		return game:GetService("CoreGui")
	end)
	if okCore and core then
		table.insert(raizes, core)
	end
	for _, raiz in ipairs(raizes) do
		local ok, gui = pcall(function()
			return raiz:FindFirstChild("Luna UI")
		end)
		if ok and gui then
			local main = gui:FindFirstChild("SmartWindow")
			if main then
				return main
			end
		end
	end
	return nil
end

local tamanhoAberto = UDim2.fromOffset(675, 424)
local larguraMinimizada = 500
local infoTween = TweenInfo.new(0.25, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)

local function minimizarJanela()
	local main = acharJanelaLuna()
	if not main then
		return
	end
	if not minimizado and main.Size.X.Offset > 0 then
		tamanhoAberto = main.Size -- guarda o tamanho atual para restaurar depois
	end
	minimizado = true
	pcall(function()
		main.Controls.ToggleSize.ImageLabel.Image = "rbxassetid://11036884234"
	end)
	main.Elements.Visible = false
	main.Navigation.Visible = false
	TweenService:Create(main, infoTween, { Size = UDim2.fromOffset(larguraMinimizada, 42) }):Play()
end

local function restaurarJanela()
	local main = acharJanelaLuna()
	if not main then
		minimizado = false
		return
	end
	minimizado = false
	pcall(function()
		main.Controls.ToggleSize.ImageLabel.Image = "rbxassetid://10137941941"
	end)
	main.Elements.Visible = true
	main.Navigation.Visible = true
	TweenService:Create(main, infoTween, { Size = tamanhoAberto }):Play()
end

local conexaoMinimizar = UserInputService.InputBegan:Connect(function(entrada, processadoPeloJogo)
	if processadoPeloJogo then
		return
	end
	if entrada.KeyCode ~= TECLA_MINIMIZAR then
		return
	end
	-- Painel fechado no X: quem reabre é o bind do próprio Luna (roda antes do nosso),
	-- então aqui só esperamos o próximo RightShift para minimizar de novo.
	if Window.State == false then
		minimizado = false
		return
	end
	if minimizado then
		restaurarJanela()
	else
		minimizarJanela()
	end
end)

local function apiPets()
	return genv.AutoAtaquePets
end

local function apiClick()
	return genv.AutoClickRapido
end

local function setPetsLigado(v)
	local ap = apiPets()
	if ap then
		if v then
			ap.ligar()
		else
			ap.desligar()
		end
	end
end

local function setClickLigado(v)
	local ac = apiClick()
	if ac then
		if v then
			ac.ligar()
		else
			ac.desligar()
		end
	end
end

local function setConfig(chave, v)
	local ap = apiPets()
	if ap then
		ap.config[chave] = v
	end
end

local function getPetsLigado()
	local ap = apiPets()
	return ap ~= nil and ap.estado.ligado == true
end

local function getClickLigado()
	local ac = apiClick()
	return ac ~= nil and ac.estado.ligado == true
end

local function getConfig(chave, padrao)
	local ap = apiPets()
	if ap and ap.config[chave] ~= nil then
		return ap.config[chave]
	end
	return padrao
end

Tab:CreateSection("Auto Farm")

local toggleAtaque = Tab:CreateToggle({
	Name = "Auto Ataque (pets)",
	Description = "Pets atacam qualquer inimigo dentro do círculo. Tecla X.",
	CurrentValue = getPetsLigado(),
	Callback = setPetsLigado,
}, "autoAtaque")

local toggleClick = Tab:CreateToggle({
	Name = "Auto Click",
	Description = "Cliques rápidos no botão de clique. Tecla C.",
	CurrentValue = getClickLigado(),
	Callback = setClickLigado,
}, "autoClick")

Tab:CreateSection("Ajustes do Auto Ataque")

Tab:CreateSlider({
	Name = "Raio do auto ataque (studs)",
	Range = { 10, 55 },
	Increment = 1,
	CurrentValue = getConfig("Raio", 46),
	Callback = function(v)
		setConfig("Raio", v)
	end,
}, "raio")

local toggleCirculo = Tab:CreateToggle({
	Name = "Círculo da área",
	Description = "Mostra o círculo no chão com o raio de ataque.",
	CurrentValue = getConfig("MostrarCirculo", true),
	Callback = function(v)
		setConfig("MostrarCirculo", v)
	end,
}, "circulo")

local toggleAcaoBoss = Tab:CreateToggle({
	Name = "Ação Boss (ATAQUE automático)",
	Description = "Aciona o botão ATAQUE sozinho em bosses e inimigos longe.",
	CurrentValue = getConfig("UsarAcaoBoss", true),
	Callback = function(v)
		setConfig("UsarAcaoBoss", v)
	end,
}, "acaoBoss")

local toggleDestaque = Tab:CreateToggle({
	Name = "Destacar alvo",
	Description = "Contorna o inimigo que os pets estão atacando.",
	CurrentValue = getConfig("DestacarAlvo", true),
	Callback = function(v)
		setConfig("DestacarAlvo", v)
	end,
}, "destaque")

--[[ ---------- Auto Quest (só o mundo atual: DragonBall = 1, Naruto = 2) ---------- ]]

Tab:CreateSection("Auto Quest")

local function apiQuest()
	return genv.AutoQuest
end

local function getQuestLigado()
	local aq = apiQuest()
	return aq ~= nil and aq.estado.ligado == true
end

local function getQuestConfig(chave, padrao)
	local aq = apiQuest()
	if aq and aq.config[chave] ~= nil then
		return aq.config[chave]
	end
	return padrao
end

local function setQuestConfig(chave, v)
	local aq = apiQuest()
	if aq then
		aq.config[chave] = v
	end
end

local toggleQuest = Tab:CreateToggle({
	Name = "Auto Quest (mundo atual)",
	Description = "Faz a quest só do mundo em que você está agora (DragonBall ou Naruto).",
	CurrentValue = getQuestLigado(),
	Callback = function(v)
		local aq = apiQuest()
		if aq then
			if v then
				aq.ligar()
			else
				aq.desligar()
			end
		end
	end,
}, "autoQuest")

local toggleQuestChao = Tab:CreateToggle({
	Name = "Ficar embaixo do chão (quest)",
	Description = "Flutua abaixo do chão, embaixo do inimigo da quest, enquanto os pets matam.",
	CurrentValue = getQuestConfig("FicarEmbacoDoChao", true),
	Callback = function(v)
		setQuestConfig("FicarEmbacoDoChao", v)
	end,
}, "questChao")

Tab:CreateSlider({
	Name = "Profundidade embaixo do chão (quest)",
	Range = { 2, 14 },
	Increment = 1,
	CurrentValue = getQuestConfig("Profundidade", 5),
	Callback = function(v)
		setQuestConfig("Profundidade", v)
	end,
}, "questProfundidade")

local parQuestStatus = Tab:CreateParagraph({
	Title = "Status da Quest",
	Text = "Aguardando...",
})

-- Mantém os toggles iguais ao estado real (teclas X / C ou mudanças externas).
local monitorados = {
	{ elem = toggleAtaque, get = getPetsLigado },
	{ elem = toggleClick, get = getClickLigado },
	{ elem = toggleCirculo, get = function() return getConfig("MostrarCirculo", true) == true end },
	{ elem = toggleAcaoBoss, get = function() return getConfig("UsarAcaoBoss", true) == true end },
	{ elem = toggleDestaque, get = function() return getConfig("DestacarAlvo", true) == true end },
	{ elem = toggleQuest, get = getQuestLigado },
	{ elem = toggleQuestChao, get = function() return getQuestConfig("FicarEmbacoDoChao", true) == true end },
}

--[[ ===================== ABA EGGS (abaixo de Farm, acima de Trial) ===================== ]]

local TabEggs = Window:CreateTab({
	Name = "Eggs",
	Icon = "6031265978", -- star_rate (estrela)
	ImageSource = "Custom",
	ShowTitle = true,
})

local function apiEgg()
	return genv.AutoEgg
end

local function getEggLigado()
	local ae = apiEgg()
	return ae ~= nil and ae.estado.ligado == true
end

local function nomeDoBannerAtual()
	local ae = apiEgg()
	local b = ae and ae.estado.banner or "dragon"
	return (ae and ae.nomes and ae.nomes[b]) or "Dragon Ball"
end

TabEggs:CreateSection("Abrir estrela")

TabEggs:CreateDropdown({
	Name = "Mundo da estrela",
	Description = "Escolha o mundo: a estrela dele começa a girar sozinha.",
	Options = { "Dragon Ball", "Naruto", "JoJo", "Natal (Candy)" },
	CurrentOption = { nomeDoBannerAtual() },
	MultipleOptions = false,
	SpecialType = nil,
	Callback = function(opt)
		local ae = apiEgg()
		if ae then
			ae.selecionarBanner(opt)
		end
	end,
}, "eggBanner")

local toggleEgg = TabEggs:CreateToggle({
	Name = "Girar estrela (auto abrir)",
	Description = "Abre estrelas do mundo selecionado até faltar moeda ou o inventário encher.",
	CurrentValue = getEggLigado(),
	Callback = function(v)
		local ae = apiEgg()
		if ae then
			if v then
				ae.ligar()
			else
				ae.desligar()
			end
		end
	end,
}, "eggGirar")

TabEggs:CreateButton({
	Name = "Girar 1 estrela agora",
	Description = "Faz um giro manual no mundo selecionado.",
	Callback = function()
		local ae = apiEgg()
		if ae then
			ae.girarUmaVez()
		end
	end,
})

local parEggStatus = TabEggs:CreateParagraph({
	Title = "Status do Gacha",
	Text = "Aguardando...",
})

--[[ ---------- Auto fusão (aba Eggs): pets novos do giro viram comida do pet alvo ---------- ]]

local PLACEHOLDER_PET = "(escolha um pet)"
local opcoesPetParaUid = {}
local ddPetAlvo = nil
local ultimoOptPet = nil
local ultimaAssinaturaPets = nil

-- Monta as opções do dropdown a partir de AutoEgg.listarPets()
local function montarOpcoesPets()
	local ae = apiEgg()
	local mapa = {}
	local uidParaRotulo = {}
	local ops = {}
	if ae and type(ae.listarPets) == "function" then
		local okLista, lista = pcall(ae.listarPets)
		if okLista and type(lista) == "table" then
			for _, p in ipairs(lista) do
				if p and p.rotulo and p.u then
					table.insert(ops, p.rotulo)
					mapa[p.rotulo] = p.u
					uidParaRotulo[p.u] = p.rotulo
				end
			end
		end
	end
	local alvoUid = ae and ae.estado and ae.estado.petAlvo
	local alvoRotulo = alvoUid and uidParaRotulo[alvoUid] or nil
	return ops, alvoRotulo, mapa
end

local opsPetIniciais, alvoPetInicial, mapaPetInicial = montarOpcoesPets()
opcoesPetParaUid = mapaPetInicial
local opcoesDropdownPet = { PLACEHOLDER_PET }
for _, r in ipairs(opsPetIniciais) do
	table.insert(opcoesDropdownPet, r)
end
local selecaoPetInicial = alvoPetInicial or PLACEHOLDER_PET
ultimoOptPet = selecaoPetInicial

TabEggs:CreateSection("Auto Fusão")

ddPetAlvo = TabEggs:CreateDropdown({
	Name = "Pet que ganha XP (alvo do auto fuse)",
	Description = "Escolha o pet que vai comer os personagens tirados ao girar a estrela.",
	Options = opcoesDropdownPet,
	CurrentOption = { selecaoPetInicial },
	MultipleOptions = false,
	SpecialType = nil,
	Callback = function(opt)
		local ae = apiEgg()
		if not ae then
			return
		end
		local mudou = opt ~= ultimoOptPet
		ultimoOptPet = opt
		if opt == PLACEHOLDER_PET then
			if mudou then
				ae.definirPetAlvo(nil)
			end
			return
		end
		local uid = opcoesPetParaUid[opt]
		if uid then
			local eraOutro = ae.estado.petAlvo ~= uid
			ae.definirPetAlvo(uid)
			-- escolher um pet alvo já liga o auto fuse
			if mudou and eraOutro and ae.setAutoFusao then
				ae.setAutoFusao(true)
			end
		end
	end,
}, "eggPetAlvo")

local function getAutoFusaoLigado()
	local ae = apiEgg()
	return ae ~= nil and ae.config ~= nil and ae.config.AutoFusao == true
end

local toggleFusao = TabEggs:CreateToggle({
	Name = "Auto fusão (pets novos viram comida)",
	Description = "Cada personagem tirado no giro é fundido no pet escolhido acima (vira XP para ele).",
	CurrentValue = getAutoFusaoLigado(),
	Callback = function(v)
		local ae = apiEgg()
		if ae and ae.setAutoFusao then
			ae.setAutoFusao(v)
		end
	end,
}, "eggAutoFusao")

local parFusaoStatus = TabEggs:CreateParagraph({
	Title = "Status da Fusão",
	Text = "Aguardando...",
})

-- Recarrega a lista de pets no dropdown (quando ganha pet novo, sobe de nível etc.)
local function atualizarListaPets(force)
	local ae = apiEgg()
	if not ddPetAlvo or not ae or type(ae.listarPets) ~= "function" then
		return
	end
	local ops, alvoRotulo, mapa = montarOpcoesPets()
	opcoesPetParaUid = mapa
	local selecao = alvoRotulo or PLACEHOLDER_PET
	local novaLista = { PLACEHOLDER_PET }
	for _, r in ipairs(ops) do
		table.insert(novaLista, r)
	end
	local assinatura = selecao .. "|" .. table.concat(novaLista, "|")
	if not force and assinatura == ultimaAssinaturaPets then
		return
	end
	ultimaAssinaturaPets = assinatura
	ultimoOptPet = selecao
	pcall(function()
		ddPetAlvo:Set({ Options = novaLista, CurrentOption = { selecao } })
	end)
end

table.insert(monitorados, { elem = toggleEgg, get = getEggLigado })
table.insert(monitorados, { elem = toggleFusao, get = getAutoFusaoLigado })

--[[ ===================== ABA TRIAL (abaixo de Farm) ===================== ]]

local TabTrial = Window:CreateTab({
	Name = "Trial",
	Icon = "113222059215061", -- ampulheta do próprio trial do jogo (HOURGLASS_ICON)
	ImageSource = "Custom",
	ShowTitle = true,
})

local function apiTrial()
	return genv.AutoTrial
end

local function getTrialLigado()
	local at = apiTrial()
	return at ~= nil and at.estado.ligado == true
end

local function getTrialConfig(chave, padrao)
	local at = apiTrial()
	if at and at.config[chave] ~= nil then
		return at.config[chave]
	end
	return padrao
end

local function setTrialConfig(chave, v)
	local at = apiTrial()
	if at then
		at.config[chave] = v
	end
end

TabTrial:CreateSection("Auto Trial")

local toggleTrial = TabTrial:CreateToggle({
	Name = "Auto Trial",
	Description = "Liga/desliga o Auto Trial inteiro (entrar, TP e botão).",
	CurrentValue = getTrialLigado(),
	Callback = function(v)
		local at = apiTrial()
		if at then
			if v then
				at.ligar()
			else
				at.desligar()
			end
		end
	end,
}, "autoTrial")

local toggleTrialEntrar = TabTrial:CreateToggle({
	Name = "Entrar automaticamente",
	Description = "Quando a trial abre, vai até o pad e entra sozinho.",
	CurrentValue = getTrialConfig("AutoEntrar", true),
	Callback = function(v)
		setTrialConfig("AutoEntrar", v)
	end,
}, "trialEntrar")

local toggleTrialTp = TabTrial:CreateToggle({
	Name = "TP embaixo do chão (flutuando)",
	Description = "Vai para debaixo do boss, abaixo do chão da sala, e flutua lá.",
	CurrentValue = getTrialConfig("TPEmbacoDoChao", true),
	Callback = function(v)
		setTrialConfig("TPEmbacoDoChao", v)
	end,
}, "trialTp")

local toggleTrialBotao = TabTrial:CreateToggle({
	Name = "Auto pressionar botão",
	Description = "Aciona sozinho o botão que aparece no trial (a cada 5 waves).",
	CurrentValue = getTrialConfig("AutoBotao", true),
	Callback = function(v)
		setTrialConfig("AutoBotao", v)
	end,
}, "trialBotao")

local toggleTrialVoltar = TabTrial:CreateToggle({
	Name = "Voltar para onde estava após a trial",
	Description = "Ao terminar a trial, teleporta de volta para a posição em que você estava antes de ir para o lobby (não fica no void).",
	CurrentValue = getTrialConfig("VoltarParaIlha", true),
	Callback = function(v)
		setTrialConfig("VoltarParaIlha", v)
	end,
}, "trialVoltar")

local toggleTrialEquip = TabTrial:CreateToggle({
	Name = "Manter personagens equipados na trial",
	Description = "Salva o time equipado antes de entrar e re-equipa sozinho se o jogo desequipar os personagens na trial.",
	CurrentValue = getTrialConfig("ManterEquipados", true),
	Callback = function(v)
		setTrialConfig("ManterEquipados", v)
	end,
}, "trialEquip")

TabTrial:CreateSlider({
	Name = "Profundidade abaixo do chão (studs)",
	Range = { 2, 14 },
	Increment = 1,
	CurrentValue = getTrialConfig("Profundidade", 5),
	Callback = function(v)
		setTrialConfig("Profundidade", v)
	end,
}, "trialProfundidade")

local parTrialStatus = TabTrial:CreateParagraph({
	Title = "Status do Trial",
	Text = "Aguardando...",
})

table.insert(monitorados, { elem = toggleTrial, get = getTrialLigado })
table.insert(monitorados, { elem = toggleTrialEntrar, get = function() return getTrialConfig("AutoEntrar", true) == true end })
table.insert(monitorados, { elem = toggleTrialTp, get = function() return getTrialConfig("TPEmbacoDoChao", true) == true end })
table.insert(monitorados, { elem = toggleTrialBotao, get = function() return getTrialConfig("AutoBotao", true) == true end })
table.insert(monitorados, { elem = toggleTrialVoltar, get = function() return getTrialConfig("VoltarParaIlha", true) == true end })
table.insert(monitorados, { elem = toggleTrialEquip, get = function() return getTrialConfig("ManterEquipados", true) == true end })

--[[ ===================== ABA CONFIGS (abaixo de Trial) ===================== ]]

local TabConfigs = Window:CreateTab({
	Name = "Configs",
	Icon = "6031734877", -- tune (chaves de ajuste)
	ImageSource = "Custom",
	ShowTitle = true,
})

local Lighting = game:GetService("Lighting")

-- Configs salvas entre reloads
local cfg = genv.PurpleFarmConfig
if type(cfg) ~= "table" then
	cfg = {}
end
if cfg.antiAfk == nil then cfg.antiAfk = true end
if cfg.semFog == nil then cfg.semFog = false end
if cfg.speedOn == nil then cfg.speedOn = false end
if cfg.speedValor == nil then cfg.speedValor = 60 end
if cfg.jumpOn == nil then cfg.jumpOn = false end
if cfg.jumpValor == nil then cfg.jumpValor = 14 end
genv.PurpleFarmConfig = cfg

-- Remover névoa: zera fog + atmosfera (guarda os valores originais para restaurar)
local fogOriginal = nil
local function aplicarFog(ligado)
	if ligado then
		local atm = Lighting:FindFirstChildOfClass("Atmosphere")
		if not fogOriginal then
			fogOriginal = {
				fogStart = Lighting.FogStart,
				fogEnd = Lighting.FogEnd,
				atm = atm,
				density = atm and atm.Density,
				haze = atm and atm.Haze,
				glare = atm and atm.Glare,
			}
		end
		pcall(function()
			Lighting.FogStart = 0
			Lighting.FogEnd = 1e7
			local a = Lighting:FindFirstChildOfClass("Atmosphere")
			if a then
				if a.Density ~= 0 then a.Density = 0 end
				if a.Haze ~= 0 then a.Haze = 0 end
				if a.Glare ~= 0 then a.Glare = 0 end
			end
		end)
	else
		-- Restaura o fog/atmosfera original. Se os valores guardados vieram já zerados
		-- (ex.: script recarregado com o toggle ligado), usa os valores padrão do mapa.
		pcall(function()
			local fogStart = (fogOriginal and fogOriginal.fogStart) or 0
			local fogEnd = (fogOriginal and fogOriginal.fogEnd) or 100000
			if fogEnd > 1e6 then
				fogEnd = 100000
			end
			Lighting.FogStart = fogStart
			Lighting.FogEnd = fogEnd
			local a = (fogOriginal and fogOriginal.atm and fogOriginal.atm.Parent) and fogOriginal.atm or Lighting:FindFirstChildOfClass("Atmosphere")
			if a then
				local d = (fogOriginal and fogOriginal.density) or 0
				local hz = (fogOriginal and fogOriginal.haze) or 0
				a.Density = (d and d > 0.001) and d or 0.36
				a.Haze = (hz and hz > 0.001) and hz or 1.4
				a.Glare = (fogOriginal and fogOriginal.glare) or 0
			end
		end)
		fogOriginal = nil
	end
end

-- Anti AFK: aperta uma tecla neutra (F13 / F14, alternando) de vez em quando.
-- O AntiAFK do jogo conta o tempo sem input do UserInputService e depois manda
-- "reconectar"; o keypress gera um InputBegan de verdade e zera esse relógio.
-- F13/F14 não abrem menu nenhum no Roblox (F9 abre o console de estatísticas).
local VKS_ANTI_AFK = { 0x7C, 0x7D } -- F13, F14
local indiceAntiAfk = 0
local ultimoAntiAfk = 0
local function tocarAntiAfk()
	if os.clock() - ultimoAntiAfk < 40 then
		return
	end
	ultimoAntiAfk = os.clock()
	indiceAntiAfk = indiceAntiAfk % #VKS_ANTI_AFK + 1
	local vk = VKS_ANTI_AFK[indiceAntiAfk]
	local feito = false
	if type(keypress) == "function" and type(keyrelease) == "function" then
		feito = pcall(function()
			keypress(vk)
			task.delay(0.08, function()
				pcall(keyrelease, vk)
			end)
		end)
	end
	if not feito then
		pcall(function()
			local vu = game:GetService("VirtualUser")
			vu:CaptureController()
			vu:ClickButton1(Vector2.new(2, 2))
		end)
	end
end

-- Movimento: velocidade e altura do pulo
local function humanoide()
	local ch = LocalPlayer.Character
	return ch and ch:FindFirstChildOfClass("Humanoid")
end

local function aplicarMovimento()
	if not cfg.speedOn and not cfg.jumpOn then
		return
	end
	local hum = humanoide()
	if not hum then
		return
	end
	if cfg.speedOn and hum.WalkSpeed ~= cfg.speedValor then
		hum.WalkSpeed = cfg.speedValor
	end
	if cfg.jumpOn then
		if hum.UseJumpPower then
			local jp = cfg.jumpValor * 7
			if hum.JumpPower ~= jp then
				hum.JumpPower = jp
			end
		elseif math.abs(hum.JumpHeight - cfg.jumpValor) > 0.05 then
			hum.JumpHeight = cfg.jumpValor
		end
	end
end

local function soltarVelocidade()
	local hum = humanoide()
	if hum and hum.WalkSpeed == cfg.speedValor then
		hum.WalkSpeed = 28 -- velocidade padrão do jogo
	end
end

local function soltarPulo()
	local hum = humanoide()
	if hum and not hum.UseJumpPower then
		hum.JumpHeight = 7.2 -- altura padrão do jogo
	end
end

TabConfigs:CreateSection("Utilidades")

local toggleAntiAfk = TabConfigs:CreateToggle({
	Name = "Anti AFK",
	Description = "Aperta uma tecla neutra (F13/F14) a cada ~40s para não tomar AFK/reconexão.",
	CurrentValue = cfg.antiAfk == true,
	Callback = function(v)
		cfg.antiAfk = v
		if v then
			ultimoAntiAfk = 0 -- dispara já na próxima verificação
		end
	end,
}, "cfgAntiAfk")

local toggleFog = TabConfigs:CreateToggle({
	Name = "Remover névoa (fog)",
	Description = "Zera o fog e a atmosfera do mapa. Desligar restaura o original.",
	CurrentValue = cfg.semFog == true,
	Callback = function(v)
		cfg.semFog = v
		aplicarFog(v)
	end,
}, "cfgSemFog")

TabConfigs:CreateSection("Movimento")

local toggleSpeed = TabConfigs:CreateToggle({
	Name = "Aumentar velocidade",
	Description = "Força o WalkSpeed no valor do slider abaixo.",
	CurrentValue = cfg.speedOn == true,
	Callback = function(v)
		cfg.speedOn = v
		if v then
			aplicarMovimento()
		else
			soltarVelocidade()
		end
	end,
}, "cfgSpeedOn")

local sliderSpeed = TabConfigs:CreateSlider({
	Name = "Velocidade (WalkSpeed)",
	Range = { 20, 200 },
	Increment = 2,
	CurrentValue = cfg.speedValor,
	Callback = function(v)
		cfg.speedValor = v
		if cfg.speedOn then
			aplicarMovimento()
		end
	end,
}, "cfgSpeedValor")

local toggleJump = TabConfigs:CreateToggle({
	Name = "Pular mais alto",
	Description = "Aumenta o JumpHeight no valor do slider abaixo.",
	CurrentValue = cfg.jumpOn == true,
	Callback = function(v)
		cfg.jumpOn = v
		if v then
			aplicarMovimento()
		else
			soltarPulo()
		end
	end,
}, "cfgJumpOn")

local sliderJump = TabConfigs:CreateSlider({
	Name = "Altura do pulo (JumpHeight)",
	Range = { 7, 60 },
	Increment = 1,
	CurrentValue = cfg.jumpValor,
	Callback = function(v)
		cfg.jumpValor = v
		if cfg.jumpOn then
			aplicarMovimento()
		end
	end,
}, "cfgJumpValor")

table.insert(monitorados, { elem = toggleAntiAfk, get = function() return cfg.antiAfk == true end })
table.insert(monitorados, { elem = toggleFog, get = function() return cfg.semFog == true end })
table.insert(monitorados, { elem = toggleSpeed, get = function() return cfg.speedOn == true end })
table.insert(monitorados, { elem = toggleJump, get = function() return cfg.jumpOn == true end })

--[[ ---------- Códigos (aba Configs): resgata todos os códigos de uma vez ---------- ]]

local CODIGOS_PARA_RESGATAR = {
	"Release",
	"SorryForShutdown",
	"4kCCU!",
	"2KCCU!",
}

local resgatandoCodigos = false
local parCodigos = nil

local function coletarCodigos()
	if resgatandoCodigos then
		return
	end
	resgatandoCodigos = true

	local function mostrar(texto)
		if parCodigos then
			pcall(function()
				parCodigos:Set({ Text = texto })
			end)
		end
	end

	local linhas = {}
	for i = 1, #CODIGOS_PARA_RESGATAR do
		linhas[i] = "- " .. CODIGOS_PARA_RESGATAR[i] .. ": aguardando..."
	end
	mostrar(table.concat(linhas, "\n"))

	local RedeemCode = game:GetService("ReplicatedStorage"):FindFirstChild("RedeemCode")
	for i, codigo in ipairs(CODIGOS_PARA_RESGATAR) do
		local situacao = "erro"
		if not RedeemCode then
			situacao = "RedeemCode indisponível"
		else
			for _ = 1, 3 do
				local ok, res = pcall(function()
					return RedeemCode:InvokeServer(codigo)
				end)
				if ok and type(res) == "table" then
					if res.ok then
						situacao = "resgatado ✔"
						break
					end
					local motivo = res.reason
					if motivo == "used" then
						situacao = "já resgatado"
						break
					elseif motivo == "invalid" then
						situacao = "inválido"
						break
					elseif motivo == "expired" then
						situacao = "expirado"
						break
					elseif motivo == "fast" or motivo == "loading" then
						situacao = (motivo == "fast") and "aguardando o servidor (fast)..." or "dados carregando..."
						task.wait(motivo == "fast" and 1.6 or 2.2)
					else
						situacao = tostring(motivo or "erro")
						break
					end
				else
					situacao = "erro: " .. tostring(res)
					break
				end
			end
		end
		linhas[i] = "- " .. codigo .. ": " .. situacao
		print("[PurpleFarm] código " .. codigo .. ": " .. situacao)
		mostrar(table.concat(linhas, "\n"))
		task.wait(0.5)
	end

	resgatandoCodigos = false
end

TabConfigs:CreateSection("Códigos")

local botaoCodigos = TabConfigs:CreateButton({
	Name = "Coletar todos os códigos",
	Description = "Resgata: Release, SorryForShutdown, 4kCCU!, 2KCCU!",
	Callback = function()
		task.spawn(coletarCodigos)
	end,
})

parCodigos = TabConfigs:CreateParagraph({
	Title = "Códigos",
	Text = "Clique em \"Coletar todos os códigos\" para resgatar os 4 códigos da lista.",
})

--[[ ---------- Webhook (aba Configs): avisos no Discord ---------- ]]

local cfgWebhook = genv.PurpleFarmWebhookCfg
if type(cfgWebhook) ~= "table" then
	cfgWebhook = {}
end
genv.PurpleFarmWebhookCfg = cfgWebhook
if cfgWebhook.url == nil then cfgWebhook.url = "" end
if cfgWebhook.ativo == nil then cfgWebhook.ativo = true end
if cfgWebhook.pets == nil then cfgWebhook.pets = true end
if cfgWebhook.trial == nil then cfgWebhook.trial = true end
if cfgWebhook.level == nil then cfgWebhook.level = true end

local function limparUrlWebhook(u)
	return (tostring(u or ""):gsub("^%s+", ""):gsub("%s+$", ""))
end

local function urlWebhookValida(u)
	u = limparUrlWebhook(u)
	if u == "" or u:find("%s") then
		return false
	end
	return u:match("^https?://[^/]+") ~= nil
end

local function notificarMudancaWebhook()
	local wn = genv.WebhookNotify
	if wn and type(wn.aoAlterarUrl) == "function" then
		pcall(wn.aoAlterarUrl)
	end
end

TabConfigs:CreateSection("Webhook (notificações no Discord)")

-- O CreateInput da Luna tem um bug de layout com texto longo: a caixa cresce por
-- cima do título/descrição e a URL fica ilegível. Criamos o elemento pelo Luna só
-- para reservar o espaço na lista e redesenhamos o conteúdo com um TextBox
-- full-width que corta a URL dentro da própria caixa.
local inputWebhook = TabConfigs:CreateInput({
	Name = "URL do webhook do Discord",
	Description = "Cole a URL do webhook do seu canal do Discord.",
	PlaceholderText = "https://discord.com/api/webhooks/...",
	CurrentValue = "",
	RemoveTextAfterFocusLost = false,
	Enter = false,
	MaxCharacters = 500,
	Callback = function() end,
}, "cfgWebhookUrl")

local campoWebhookBox = nil

local function montarCampoWebhook()
	local main = acharJanelaLuna()
	local elements = main and main:FindFirstChild("Elements")
	local inter = elements and elements:FindFirstChild("Interactions")
	local page = inter and inter:FindFirstChild("Configs")
	if not page then
		return false
	end
	local frame = nil
	for _, c in ipairs(page:GetChildren()) do
		if c:IsA("Frame") and c.Name == "URL do webhook do Discord" then
			frame = c
			break
		end
	end
	if not frame then
		return false
	end
	for _, c in ipairs(frame:GetChildren()) do
		c:Destroy()
	end
	frame.Size = UDim2.new(1, -25, 0, 102)
	frame.ClipsDescendants = false

	-- A Luna ainda tem handlers de MouseEnter/MouseLeave neste Frame que usam
	-- frame.UIStroke; mantemos um UIStroke direto no frame (com esse nome) para
	-- não gerar erro quando o mouse passa por cima do campo.
	local bordaCard = Instance.new("UIStroke")
	bordaCard.Name = "UIStroke"
	bordaCard.Thickness = 1.5
	bordaCard.Color = Color3.fromRGB(150, 70, 230)
	bordaCard.Transparency = 0.45
	bordaCard.Parent = frame

	local titulo = Instance.new("TextLabel")
	titulo.Name = "TituloWebhook"
	titulo.BackgroundTransparency = 1
	titulo.Position = UDim2.fromOffset(14, 8)
	titulo.Size = UDim2.new(1, -28, 0, 20)
	titulo.Font = Enum.Font.GothamMedium
	titulo.TextSize = 15
	titulo.TextColor3 = Color3.fromRGB(235, 235, 240)
	titulo.TextXAlignment = Enum.TextXAlignment.Left
	titulo.Text = "URL do webhook do Discord"
	titulo.ZIndex = 152
	titulo.Parent = frame

	local desc = Instance.new("TextLabel")
	desc.Name = "DescWebhook"
	desc.BackgroundTransparency = 1
	desc.Position = UDim2.fromOffset(14, 29)
	desc.Size = UDim2.new(1, -28, 0, 16)
	desc.Font = Enum.Font.Gotham
	desc.TextSize = 12
	desc.TextColor3 = Color3.fromRGB(200, 200, 212)
	desc.TextXAlignment = Enum.TextXAlignment.Left
	desc.TextTruncate = Enum.TextTruncate.AtEnd
	desc.Text = "Cole a URL do webhook do seu canal (Configurações do canal > Integrações > Webhooks)."
	desc.ZIndex = 152
	desc.Parent = frame

	local caixa = Instance.new("Frame")
	caixa.Name = "CaixaWebhook"
	caixa.Position = UDim2.fromOffset(14, 52)
	caixa.Size = UDim2.new(1, -28, 0, 36)
	caixa.BackgroundColor3 = Color3.fromRGB(18, 16, 24)
	caixa.BackgroundTransparency = 0.15
	caixa.BorderSizePixel = 0
	caixa.ClipsDescendants = true
	caixa.ZIndex = 153
	caixa.Parent = frame

	local canto = Instance.new("UICorner")
	canto.CornerRadius = UDim.new(0, 6)
	canto.Parent = caixa

	local borda = Instance.new("UIStroke")
	borda.Thickness = 1.5
	borda.Color = Color3.fromRGB(150, 70, 230)
	borda.Transparency = 0.35
	borda.Parent = caixa

	local box = Instance.new("TextBox")
	box.Name = "InputWebhook"
	box.BackgroundTransparency = 1
	box.Position = UDim2.fromOffset(10, 0)
	box.Size = UDim2.new(1, -20, 1, 0)
	box.Font = Enum.Font.Gotham
	box.TextSize = 13
	box.TextColor3 = Color3.fromRGB(240, 240, 240)
	box.PlaceholderColor3 = Color3.fromRGB(150, 150, 165)
	box.TextXAlignment = Enum.TextXAlignment.Left
	box.TextYAlignment = Enum.TextYAlignment.Center
	box.TextEditable = true
	box.ClearTextOnFocus = false
	box.Text = tostring(cfgWebhook.url or "")
	box.PlaceholderText = "https://discord.com/api/webhooks/..."
	box.ZIndex = 154
	box.Parent = caixa

	box:GetPropertyChangedSignal("Text"):Connect(function()
		cfgWebhook.url = limparUrlWebhook(box.Text)
	end)
	box.FocusLost:Connect(function()
		cfgWebhook.url = limparUrlWebhook(box.Text)
		notificarMudancaWebhook()
	end)

	campoWebhookBox = box
	return true
end

if not montarCampoWebhook() then
	task.spawn(function()
		for _ = 1, 10 do
			task.wait(0.2)
			local ok, feito = pcall(montarCampoWebhook)
			if ok and feito then
				break
			end
		end
	end)
end

local toggleWebhook = TabConfigs:CreateToggle({
	Name = "Webhook ligado",
	Description = "Liga/desliga todos os avisos no webhook.",
	CurrentValue = cfgWebhook.ativo == true,
	Callback = function(v)
		cfgWebhook.ativo = v == true
		notificarMudancaWebhook()
	end,
}, "cfgWebhookAtivo")

local toggleWebhookPets = TabConfigs:CreateToggle({
	Name = "Avisar pets míticos / secret",
	Description = "Manda mensagem quando você tira um pet Mítico+ (rank 5+) ou secret.",
	CurrentValue = cfgWebhook.pets == true,
	Callback = function(v)
		cfgWebhook.pets = v == true
	end,
}, "cfgWebhookPets")

local toggleWebhookTrial = TabConfigs:CreateToggle({
	Name = "Avisar resultado da trial",
	Description = "Manda o resultado da trial: vitória/derrota, sala (wave) alcançada, tempo, dano e Yen farmado.",
	CurrentValue = cfgWebhook.trial == true,
	Callback = function(v)
		cfgWebhook.trial = v == true
	end,
}, "cfgWebhookTrial")

local toggleWebhookLevel = TabConfigs:CreateToggle({
	Name = "Avisar level up do personagem",
	Description = "Manda mensagem quando o seu personagem sobe de nível.",
	CurrentValue = cfgWebhook.level == true,
	Callback = function(v)
		cfgWebhook.level = v == true
	end,
}, "cfgWebhookLevel")

local botaoTestarWebhook = TabConfigs:CreateButton({
	Name = "Enviar teste no webhook",
	Description = "Envia uma mensagem de teste com a imagem do banner para confirmar que a URL está certa.",
	Callback = function()
		local texto = campoWebhookBox and campoWebhookBox.Text
		if type(texto) == "string" and limparUrlWebhook(texto) ~= "" then
			cfgWebhook.url = limparUrlWebhook(texto)
			notificarMudancaWebhook()
		end
		local wn = genv.WebhookNotify
		if not wn then
			return
		end
		if not urlWebhookValida(cfgWebhook.url) then
			if wn.estado then
				wn.estado.status = "cole a URL do webhook no campo acima primeiro"
				wn.estado.ultimoErro = wn.estado.status
			end
			return
		end
		wn.enviarTeste()
	end,
})

local parWebhookStatus = TabConfigs:CreateParagraph({
	Title = "Status do Webhook",
	Text = "Aguardando...",
})

table.insert(monitorados, { elem = toggleWebhook, get = function() return cfgWebhook.ativo == true end })
table.insert(monitorados, { elem = toggleWebhookPets, get = function() return cfgWebhook.pets == true end })
table.insert(monitorados, { elem = toggleWebhookTrial, get = function() return cfgWebhook.trial == true end })
table.insert(monitorados, { elem = toggleWebhookLevel, get = function() return cfgWebhook.level == true end })

--[[ ===================== ABA SHOP (loja da trial com cristais de trial) ===================== ]]
-- Usa os mesmos remotes da loja do Urahara:
--   ItemAction:InvokeServer("trialbuy", idDoItem)   -> compra 1 poção da TRIAL_SHOP
--   ItemAction:InvokeServer("trialspeed")          -> compra o próximo nível de Trial Speed
-- O servidor valida saldo, limite de itens e o teto de Trial Speed.

local TabShop = Window:CreateTab({
	Name = "Shop",
	Icon = "6031265976", -- shopping_cart
	ImageSource = "Custom",
	ShowTitle = true,
})

local RS_GUI = game:GetService("ReplicatedStorage")
local ItemActionRemoto = RS_GUI:FindFirstChild("ItemAction")
local ItemDataMod = nil
do
	local sl = RS_GUI:FindFirstChild("SharedList")
	local lista = sl and sl:FindFirstChild("List")
	local idm = lista and lista:FindFirstChild("ItemData")
	if idm then
		local ok, res = pcall(require, idm)
		if ok and type(res) == "table" then
			ItemDataMod = res
		end
	end
end

local shopEstado = {
	processando = false,
	ultimoResultado = "nenhuma compra ainda",
}

local DESC_SHOP = {
	pot_yen = "Yen Boost (5 min): aumenta o Yen ganho em 15% por 5 minutos.",
	pot_dmg = "DMG Boost (5 min): aumenta o dano em 15% por 5 minutos.",
	pot_luck = "Luck Boost (5 min): dá +1 de sorte por 5 minutos.",
}

local function nomeItemShop(entry)
	local by = ItemDataMod and ItemDataMod.byId
	local item = by and (by[entry.give] or by[entry.id])
	return item and tostring(item.name) or tostring(entry.give or entry.id)
end

local function textoRespostaShop(id, res, preco)
	if type(res) == "table" then
		if res.ok then
			local nome = id
			local left = res.left
			local have = res.have
			if ItemDataMod and ItemDataMod.TRIAL_SHOP then
				for _, e in ipairs(ItemDataMod.TRIAL_SHOP) do
					if e.id == id then
						nome = nomeItemShop(e)
						break
					end
				end
			end
			return string.format("%s comprado ✔ — você tem %s (restam %s cristais)", nome, tostring(have or "?"), tostring(left or "?"))
		end
		local motivo = tostring(res.reason or "erro")
		if motivo == "poor" then
			local saldo = tonumber(LocalPlayer:GetAttribute("It_timetrial")) or 0
			return string.format("cristais insuficientes — precisa %s, tem %d", tostring(preco or "?"), saldo)
		elseif motivo == "full" then
			return "limite desse item atingido"
		elseif motivo == "max" then
			return "já está no nível máximo"
		end
		return "não foi possível comprar (" .. motivo .. ")"
	end
	return "não foi possível comprar (" .. tostring(res) .. ")"
end

local function comprarShopItem(id)
	if shopEstado.processando then
		return
	end
	if not ItemActionRemoto then
		shopEstado.ultimoResultado = "ItemAction não encontrado"
		return
	end
	local entry = nil
	if ItemDataMod and ItemDataMod.TRIAL_SHOP then
		for _, e in ipairs(ItemDataMod.TRIAL_SHOP) do
			if e.id == id then
				entry = e
				break
			end
		end
	end
	if not entry then
		shopEstado.ultimoResultado = "item desconhecido: " .. tostring(id)
		return
	end
	shopEstado.processando = true
	shopEstado.ultimoResultado = "comprando " .. nomeItemShop(entry) .. "..."
	local ok, res = pcall(function()
		return ItemActionRemoto:InvokeServer("trialbuy", id)
	end)
	shopEstado.ultimoResultado = ok and textoRespostaShop(id, res, entry.price) or ("erro: " .. tostring(res):sub(1, 100))
	shopEstado.processando = false
end

local function comprarTrialSpeed()
	if shopEstado.processando then
		return
	end
	if not ItemActionRemoto then
		shopEstado.ultimoResultado = "ItemAction não encontrado"
		return
	end
	shopEstado.processando = true
	shopEstado.ultimoResultado = "comprando melhoria de Trial Speed..."
	local ok, res = pcall(function()
		return ItemActionRemoto:InvokeServer("trialspeed")
	end)
	if ok and type(res) == "table" and res.ok then
		shopEstado.ultimoResultado = string.format(
			"Trial Speed comprado ✔ — nível %s (restam %s cristais)",
			tostring(res.level or "?"), tostring(res.left or "?")
		)
	elseif ok and type(res) == "table" and res.reason == "poor" then
		local speed = tonumber(LocalPlayer:GetAttribute("TrialSpeed")) or 0
		local prox = ItemDataMod and ItemDataMod.TRIAL_SPEED and ItemDataMod.TRIAL_SPEED[speed + 1]
		shopEstado.ultimoResultado = string.format(
			"cristais insuficientes para o próximo Trial Speed%s",
			prox and (" (precisa " .. tostring(prox.price or "?") .. ")") or ""
		)
	else
		shopEstado.ultimoResultado = "não foi possível comprar Trial Speed: "
			.. (ok and (type(res) == "table" and tostring(res.reason or res.ok) or tostring(res)) or tostring(res))
	end
	shopEstado.processando = false
end

TabShop:CreateSection("Loja da Trial (cristais de trial)")

local parShopStatus = TabShop:CreateParagraph({
	Title = "Saldo e compras",
	Text = "Aguardando...",
})

if ItemDataMod and ItemDataMod.TRIAL_SHOP then
	for _, entry in ipairs(ItemDataMod.TRIAL_SHOP) do
		local nome = nomeItemShop(entry)
		local desc = DESC_SHOP[entry.id]
			or ((ItemDataMod.byId[entry.give] and tostring(ItemDataMod.byId[entry.give].desc)) or "")
		TabShop:CreateButton({
			Name = string.format("Comprar %s — %d cristais", nome, tonumber(entry.price) or 0),
			Description = desc,
			Callback = function()
				comprarShopItem(entry.id)
			end,
		})
	end
else
	TabShop:CreateParagraph({
		Title = "Loja",
		Text = "ItemData/TRIAL_SHOP não encontrado no cliente.",
	})
end

TabShop:CreateSection("Trial Speed (bônus permanente)")

local btnTrialSpeed = TabShop:CreateButton({
	Name = "Comprar próxima melhoria de Trial Speed",
	Description = "Trial Speed I: 100 cristais | Trial Speed II: 500 cristais. O servidor cobra o próximo nível e não passa do máximo (2).",
	Callback = function()
		comprarTrialSpeed()
	end,
})

local API = {
	window = Window,
	tab = Tab,
	tabEggs = TabEggs,
	tabTrial = TabTrial,
	tabConfigs = TabConfigs,
	tabShop = TabShop,
	configs = cfg,
	codigos = CODIGOS_PARA_RESGATAR,
	coletarCodigos = coletarCodigos,
	eggPetAlvoDropdown = ddPetAlvo,
	atualizarPets = atualizarListaPets,
	webhook = {
		input = campoWebhookBox,
		lunaInput = inputWebhook,
		testar = botaoTestarWebhook,
		config = cfgWebhook,
	},
	shop = {
		estado = shopEstado,
		comprar = comprarShopItem,
		comprarSpeed = comprarTrialSpeed,
		itemData = ItemDataMod,
	},
	toggles = {
		ataque = toggleAtaque,
		click = toggleClick,
		circulo = toggleCirculo,
		acaoBoss = toggleAcaoBoss,
		destaque = toggleDestaque,
		eggGirar = toggleEgg,
		eggAutoFusao = toggleFusao,
		autoTrial = toggleTrial,
		trialEntrar = toggleTrialEntrar,
		trialTp = toggleTrialTp,
		trialBotao = toggleTrialBotao,
		trialVoltar = toggleTrialVoltar,
		trialEquip = toggleTrialEquip,
		autoQuest = toggleQuest,
		questChao = toggleQuestChao,
		antiAfk = toggleAntiAfk,
		semFog = toggleFog,
		speedOn = toggleSpeed,
		jumpOn = toggleJump,
		webhookAtivo = toggleWebhook,
		webhookPets = toggleWebhookPets,
		webhookTrial = toggleWebhookTrial,
		webhookLevel = toggleWebhookLevel,
	},
	sliders = {
		speed = sliderSpeed,
		jump = sliderJump,
	},
	destroy = function()
		if conexaoMinimizar then
			conexaoMinimizar:Disconnect()
			conexaoMinimizar = nil
		end
		pcall(function()
			Luna:Destroy()
		end)
	end,
}
genv.AutoGui = API

-- Loop dos sistemas da aba Configs (anti afk, fog, velocidade, pulo)
task.spawn(function()
	while genv.AutoGui == API do
		pcall(function()
			if cfg.antiAfk then
				tocarAntiAfk()
			end
			if cfg.semFog then
				aplicarFog(true)
			end
			aplicarMovimento()
		end)
		task.wait(0.4)
	end
end)

local ultimoStatusTrial = nil
local ultimoStatusQuest = nil
local ultimoStatusEgg = nil
local ultimoStatusFusao = nil
local ultimoStatusWebhook = nil
local ultimoStatusShop = nil
local proximoRefreshPets = 0
task.spawn(function()
	while genv.AutoGui == API do
		for _, item in ipairs(monitorados) do
			local real = item.get()
			local atual = item.elem.CurrentValue
			if atual ~= nil and atual ~= real then
				pcall(function()
					item.elem:Set({ CurrentValue = real })
				end)
			end
		end

		-- Status do trial na aba Trial
		local at = apiTrial()
		if at and parTrialStatus then
			local texto
			if at.estado.emTrial then
				local alvo = at.estado.boss and ("boss: " .. at.estado.boss.Name) or "sem inimigos"
				texto = string.format(
					"Na trial | fase: %s | sala: %s | inimigos: %d | %s | %s",
					tostring(at.estado.fase or "?"),
					tostring(at.estado.sala or 0),
					at.estado.inimigos or 0,
					alvo,
					at.estado.alvoFlutuar and "flutuando embaixo do chão" or "fora do chão"
				)
			else
				texto = "Fora da trial. " .. (at.estado.ligado and "Auto Trial armado: entro quando a trial abrir." or "Auto Trial desligado.")
				if at.estado.retorno then
					texto = texto .. " | voltando para a posição de antes da trial..."
				end
			end
			if texto ~= ultimoStatusTrial then
				ultimoStatusTrial = texto
				pcall(function()
					parTrialStatus:Set({ Text = texto })
				end)
			end
		end

		-- Status da quest na aba Farm
		local aq = apiQuest()
		if aq and parQuestStatus then
			local e = aq.estado
			local texto
			if not e.ligado then
				texto = "Auto Quest desligado."
			else
				local sis = e.sistema
				if not sis then
					texto = string.format("Mundo %s: %s", tostring(e.mundo), tostring(e.status))
				else
					texto = string.format(
						"%s | %s | etapa %s/%s%s | %s | %s | %s",
						sis.mundo,
						tostring(e.estadoQuest or "none"),
						tostring(e.stage or "?"),
						tostring(sis.dados and #sis.dados.stages or "?"),
						e.titulo and (" — " .. e.titulo) or "",
						e.progressoTexto ~= "" and e.progressoTexto or "-",
						e.status or "",
						e.dentro and "embaixo do chão" or "fora do chão"
					)
				end
			end
			if texto ~= ultimoStatusQuest then
				ultimoStatusQuest = texto
				pcall(function()
					parQuestStatus:Set({ Text = texto })
				end)
			end
		end

		-- Status do gacha na aba Eggs
		local ae = apiEgg()
		if ae and parEggStatus then
			local e = ae.estado
			local texto = string.format(
				"Mundo: %s | %s | custo: %d %s | saldo: %d %s | inventário: %s | giros: %d | %s",
				nomeDoBannerAtual(),
				e.ligado and "GIRANDO" or "parado",
				e.custo or 0,
				tostring(e.moeda or "Yen"),
				e.saldo or 0,
				tostring(e.moeda or "Yen"),
				tostring(e.inventario or "?"),
				e.giros or 0,
				tostring(e.status or "")
			)
			if texto ~= ultimoStatusEgg then
				ultimoStatusEgg = texto
				pcall(function()
					parEggStatus:Set({ Text = texto })
				end)
			end
		end

		-- Status da fusão na aba Eggs
		if ae and parFusaoStatus then
			local e = ae.estado or {}
			local alvo = ae.petAlvo and ae.petAlvo() or nil
			local texto = string.format(
				"Auto fusão: %s | alvo: %s | comida usada: %d | fusões: %d | última: %s | %s",
				(ae.config and ae.config.AutoFusao) and "LIGADA" or "desligada",
				alvo and alvo.rotulo or "nenhum selecionado",
				tostring(e.petsComidos or 0),
				tostring(e.fusoes or 0),
				tostring(e.ultimaFusao or "nenhuma ainda"),
				tostring(e.statusFusao or "")
			)
			if texto ~= ultimoStatusFusao then
				ultimoStatusFusao = texto
				pcall(function()
					parFusaoStatus:Set({ Text = texto })
				end)
			end
		end

		-- Status do webhook na aba Configs
		if parWebhookStatus then
			local wn = genv.WebhookNotify
			local texto
			if wn and type(wn) == "table" then
				local we = wn.estado or {}
				texto = string.format(
					"URL: %s | webhook: %s | envios: %d | falhas: %d | último envio: %s | %s",
					urlWebhookValida(cfgWebhook.url) and "configurada ✔" or "NÃO configurada (cole a URL acima)",
					cfgWebhook.ativo == true and "LIGADO" or "desligado",
					tonumber(we.enviadas) or 0,
					tonumber(we.falhas) or 0,
					(we.ultimoEnvio and we.ultimoEnvio ~= "") and tostring(we.ultimoEnvio) or "-",
					tostring(we.status or "")
				)
			else
				texto = "WebhookNotify não está carregado (rode/recarregue o webhook_notify.luau)."
			end
			if texto ~= ultimoStatusWebhook then
				ultimoStatusWebhook = texto
				pcall(function()
					parWebhookStatus:Set({ Text = texto })
				end)
			end
		end

		-- Status da loja na aba Shop (cristais, Trial Speed, poções e última compra)
		if parShopStatus then
			local cristais = tonumber(LocalPlayer:GetAttribute("It_timetrial")) or 0
			local speed = tonumber(LocalPlayer:GetAttribute("TrialSpeed")) or 0
			local maxSpeed = (ItemDataMod and ItemDataMod.TRIAL_SPEED and #ItemDataMod.TRIAL_SPEED) or 2
			local prox = ItemDataMod and ItemDataMod.TRIAL_SPEED and ItemDataMod.TRIAL_SPEED[speed + 1]
			local texto = string.format(
				"Cristais de trial: %d | Trial Speed: %d/%d%s | poções: pot_yen=%d pot_dmg=%d pot_luck=%d | última compra: %s",
				cristais,
				speed,
				maxSpeed,
				prox and (" (próximo: " .. tostring(prox.name) .. " — " .. tostring(prox.price) .. " cristais)") or " (MÁXIMO)",
				tonumber(LocalPlayer:GetAttribute("It_trial_yen")) or 0,
				tonumber(LocalPlayer:GetAttribute("It_trial_dmg")) or 0,
				tonumber(LocalPlayer:GetAttribute("It_trial_luck")) or 0,
				tostring(shopEstado.ultimoResultado)
			)
			if texto ~= ultimoStatusShop then
				ultimoStatusShop = texto
				pcall(function()
					parShopStatus:Set({ Text = texto })
				end)
			end
		end

		-- Atualiza a lista de pets do dropdown de fusão de vez em quando
		if os.clock() >= proximoRefreshPets then
			proximoRefreshPets = os.clock() + 0.8
			pcall(atualizarListaPets, false)
		end

		task.wait(0.25)
	end
end)

print("[PurpleFarm] GUI carregada (tema preto + roxo).")

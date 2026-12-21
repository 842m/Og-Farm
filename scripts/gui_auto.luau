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

-- Configs persistentes (usadas também pelo seletor de idioma)
local cfgPersist = genv.PurpleFarmConfig
if type(cfgPersist) ~= "table" then
	cfgPersist = {}
end
genv.PurpleFarmConfig = cfgPersist
if cfgPersist.lang ~= "en" and cfgPersist.lang ~= "pt" then
	cfgPersist.lang = "pt"
end

local LANG = cfgPersist.lang

-- tr(pt, en): devolve o texto em português ou inglês conforme o idioma escolhido
local function tr(pt, en)
	if LANG == "en" then
		return en
	end
	return pt
end

-- Tradução das mensagens de status geradas pelos scripts de automação (AutoEgg,
-- AutoQuest, WebhookNotify etc.), que são escritas em português.
local function trStatus(texto)
	local t = tostring(texto or "")
	if LANG ~= "en" or t == "" then
		return t
	end
	-- padrões dinâmicos primeiro
	t = t:gsub("^sem (%S+) suficiente %(precisa (%d+), tem (%d+)%) — aguardando você farmar para girar de novo%.?%.?%.?$",
		"no %1 enough (need %2, have %3) — waiting for you to farm to spin again...")
	t = t:gsub("^sem quest no mundo (.+)$", "no quest in world %1")
	t = t:gsub("^sem dados da etapa (.+)$", "no data for stage %1")
	t = t:gsub("^giro (%d+) %((.-)%)%: (.*)$", "spin %1 (%2): %3")
	t = t:gsub("^fundindo (%d+) pet%(s%) em (.*)%.%.%.$", "fusing %1 pet(s) into %2...")
	t = t:gsub("^falha %((.-)%)%: (.*)$", "failure (%1): %2")
	t = t:gsub("^falhou %((.-)%) — continuo ligado, tento de novo em (%d+)s$",
		"failed (%1) — still on, retrying in %2s")
	t = t:gsub("^falhou%: (.*)$", "failed: %1")
	t = t:gsub("^erro%: (.*)$", "error: %1")
	t = t:gsub("^cooldown do servidor %(fast%)%.%.%. próximo giro em (.*)$", "server cooldown (fast)... next spin in %1")
	t = t:gsub("^tentando de novo em (.*)$", "retrying in %1")
	t = t:gsub("^inventário cheio %((.-)%) — continuo ligado esperando abrir vaga$", "inventory full (%1) — still on, waiting for a free slot")
	t = t:gsub("^indo para a estação (.*)%.%.%.$", "going to station %1...")
	t = t:gsub("^estação (.-) não encontrada no mapa$", "station %1 not found on the map")
	t = t:gsub("^matando (.-) — (.*)$", "killing %1 — %2")
	t = t:gsub("^aguardando (.-) nascer — (.*)$", "waiting for %1 to spawn — %2")
	t = t:gsub("^falando com (.*)$", "talking to %1")
	t = t:gsub("^voltando para (.*)$", "returning to %1")
	-- frases fixas
	local lista = {
		{ "pausado (trial tem prioridade)", "paused (trial has priority)" },
		{ "pausado (na trial)", "paused (in trial)" },
		{ "pausado (abrindo estrelas - Eggs)", "paused (opening stars - Eggs)" },
		{ "Auto Quest desligado", "Auto Quest off" },
		{ "Natal desativado neste servidor (NatalRemovido) — sem estação e sem como farmar Candy agora", "Christmas disabled on this server (NatalRemovido) — no station and no way to farm Candy right now" },
		{ "não encontrada no mapa", "not found on the map" },
		{ "dados da quest indisponíveis", "quest data unavailable" },
		{ "coletando recompensa (claim)", "collecting reward (claim)" },
		{ "quest concluída ✔ (recompensa final entregue)", "quest completed ✔ (final reward delivered)" },
		{ "etapa completa — aguardando COLETAR", "stage complete — waiting to COLLECT" },
		{ "pronto — URL configurada", "ready — URL configured" },
		{ "URL do webhook não configurada (aba Configs)", "webhook URL not configured (Settings tab)" },
		{ "URL do webhook inválida ou não configurada (aba Configs)", "invalid or unconfigured webhook URL (Settings tab)" },
		{ "webhook desligado (aba Configs)", "webhook off (Settings tab)" },
		{ "cole a URL do webhook na aba Configs primeiro", "paste the webhook URL in Settings first" },
		{ "enviando teste...", "sending test..." },
		{ "enviado: ", "sent: " },
		{ "auto fusão desligada", "auto fuse off" },
		{ "auto fusão LIGADA — pets novos viram comida para ", "auto fuse ON — new pets become food for " },
		{ "auto fusão: escolha o pet que ganha XP na aba Eggs", "auto fuse: choose the pet that gains XP in the Eggs tab" },
		{ "escolha o pet que ganha XP na aba Eggs", "choose the pet that gains XP in the Eggs tab" },
		{ "nenhum pet alvo selecionado", "no target pet selected" },
		{ "pet alvo não encontrado no inventário — escolha outro na aba Eggs", "target pet not found in inventory — choose another in the Eggs tab" },
		{ "nenhum pet elegível para virar comida (precisa estar desbloqueado e fora do time)", "no eligible pet to become food (must be unlocked and off the team)" },
		{ "nenhum pet novo pôde virar comida", "no new pet could become food" },
		{ " (travado ou equipado)", " (locked or equipped)" },
		{ "pet alvo já está no nível máximo", "target pet is already at max level" },
		{ "o servidor recusou: os pets de comida precisam estar desbloqueados e fora do time", "server refused: food pets must be unlocked and off the team" },
		{ "erro na fusão: ", "fusion error: " },
		{ " — subiu para Nv", " — leveled up to Lv" },
		{ "nenhuma ainda", "none yet" },
		{ "pet alvo: ", "target pet: " },
		{ "desligado", "off" },
	}
	for _, par in ipairs(lista) do
		local ini = 1
		while true do
			local a, b = t:find(par[1], ini, true)
			if not a then
				break
			end
			t = t:sub(1, a - 1) .. par[2] .. t:sub(b + 1)
			ini = a + #par[2]
		end
	end
	return t
end

local Luna = nil
local construir

-- Recria o painel inteiro no idioma novo (recarrega a Luna e roda construir() de novo)
local function recriarInterface()
	if genv.AutoGui and type(genv.AutoGui.destroy) == "function" then
		pcall(genv.AutoGui.destroy)
	end
	genv.AutoGui = nil
	local okL, novoLuna = pcall(function()
		return loadstring(game:HttpGet(URL_LUNA, true))()
	end)
	if not okL or not novoLuna then
		warn("[PurpleFarm] Falha ao recarregar a Luna: " .. tostring(novoLuna))
		return
	end
	Luna = novoLuna
	LANG = cfgPersist.lang
	construir()
end

construir = function()

-- Tema: fundo escuro/preto da Luna + gradiente roxo nos destaques
Luna.ThemeGradient = ColorSequence.new({
	ColorSequenceKeypoint.new(0.00, Color3.fromRGB(178, 104, 255)),
	ColorSequenceKeypoint.new(0.50, Color3.fromRGB(128, 58, 238)),
	ColorSequenceKeypoint.new(1.00, Color3.fromRGB(214, 160, 255)),
})

local Window = Luna:CreateWindow({
	Name = "OG FARM",
	Subtitle = "Version 1.0.2",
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
	Name = tr("Auto Ataque (pets)", "Auto Attack (pets)"),
	Description = tr("Pets atacam qualquer inimigo dentro do círculo. Tecla X.", "Pets attack any enemy inside the circle. Key X."),
	CurrentValue = getPetsLigado(),
	Callback = setPetsLigado,
}, "autoAtaque")

local toggleClick = Tab:CreateToggle({
	Name = "Auto Click",
	Description = tr("Cliques rápidos no botão de clique. Tecla C.", "Fast clicks on the click button. Key C."),
	CurrentValue = getClickLigado(),
	Callback = setClickLigado,
}, "autoClick")

Tab:CreateSection(tr("Ajustes do Auto Ataque", "Auto Attack Settings"))

Tab:CreateSlider({
	Name = tr("Raio do auto ataque (studs)", "Auto attack radius (studs)"),
	Range = { 10, 55 },
	Increment = 1,
	CurrentValue = getConfig("Raio", 46),
	Callback = function(v)
		setConfig("Raio", v)
	end,
}, "raio")

local toggleCirculo = Tab:CreateToggle({
	Name = tr("Círculo da área", "Area circle"),
	Description = tr("Mostra o círculo no chão com o raio de ataque.", "Shows the circle on the ground with the attack radius."),
	CurrentValue = getConfig("MostrarCirculo", true),
	Callback = function(v)
		setConfig("MostrarCirculo", v)
	end,
}, "circulo")

local toggleAcaoBoss = Tab:CreateToggle({
	Name = tr("Ação Boss (ATAQUE automático)", "Boss Action (automatic ATTACK)"),
	Description = tr("Aciona o botão ATAQUE sozinho em bosses e inimigos longe.", "Triggers the ATTACK button automatically on bosses and distant enemies."),
	CurrentValue = getConfig("UsarAcaoBoss", true),
	Callback = function(v)
		setConfig("UsarAcaoBoss", v)
	end,
}, "acaoBoss")

local toggleDestaque = Tab:CreateToggle({
	Name = tr("Destacar alvo", "Highlight target"),
	Description = tr("Contorna o inimigo que os pets estão atacando.", "Outlines the enemy your pets are attacking."),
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
	Name = tr("Auto Quest (mundo atual)", "Auto Quest (current world)"),
	Description = tr("Faz a quest só do mundo em que você está agora (DragonBall ou Naruto).", "Does the quest only for the world you are in right now (Dragon Ball or Naruto)."),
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
	Name = tr("Ficar embaixo do chão (quest)", "Stay under the floor (quest)"),
	Description = tr("Flutua abaixo do chão, embaixo do inimigo da quest, enquanto os pets matam.", "Floats below the floor, under the quest enemy, while the pets kill it."),
	CurrentValue = getQuestConfig("FicarEmbacoDoChao", true),
	Callback = function(v)
		setQuestConfig("FicarEmbacoDoChao", v)
	end,
}, "questChao")

Tab:CreateSlider({
	Name = tr("Profundidade embaixo do chão (quest)", "Depth under the floor (quest)"),
	Range = { 2, 14 },
	Increment = 1,
	CurrentValue = getQuestConfig("Profundidade", 5),
	Callback = function(v)
		setQuestConfig("Profundidade", v)
	end,
}, "questProfundidade")

local parQuestStatus = Tab:CreateParagraph({
	Title = tr("Status da Quest", "Quest Status"),
	Text = tr("Aguardando...", "Waiting..."),
})

--[[ ---------- Burst de DPS máximo (spam de ClickAttack antes do ultimate) ---------- ]]

Tab:CreateSection(tr("Burst de DPS máximo", "Max DPS Burst"))

local function apiDps()
	return genv.DpsBurst
end

local function getDpsLigado()
	local ad = apiDps()
	return ad ~= nil and ad.estado.ligado == true
end

local toggleDpsBurst = Tab:CreateToggle({
	Name = tr("Burst de DPS (spam de clique + ultimate)", "DPS burst (click spam + ultimate)"),
	Description = tr(
		"Quando os pets chegam na carga 4/5 (perto do ultimate), dispara 2000 ClickAttack para o servidor contar o burst dos ultimates como DPS cheio e subir o DPS exibido/Stat_MaxDPS. Pode causar rate-limit temporário dos cliques normais.",
		"When pets reach charge 4/5 (near their ultimate), sends 2000 ClickAttack so the server counts the ultimate burst as full DPS and raises displayed DPS/Stat_MaxDPS. May briefly rate-limit normal clicks."
	),
	CurrentValue = getDpsLigado(),
	Callback = function(v)
		local ad = apiDps()
		if ad then
			if v then
				ad.ligar()
			else
				ad.desligar()
			end
		end
	end,
}, "dpsBurst")

-- Mantém os toggles iguais ao estado real (teclas X / C ou mudanças externas).
local monitorados = {
	{ elem = toggleAtaque, get = getPetsLigado },
	{ elem = toggleClick, get = getClickLigado },
	{ elem = toggleCirculo, get = function() return getConfig("MostrarCirculo", true) == true end },
	{ elem = toggleAcaoBoss, get = function() return getConfig("UsarAcaoBoss", true) == true end },
	{ elem = toggleDestaque, get = function() return getConfig("DestacarAlvo", true) == true end },
	{ elem = toggleQuest, get = getQuestLigado },
	{ elem = toggleQuestChao, get = function() return getQuestConfig("FicarEmbacoDoChao", true) == true end },
	{ elem = toggleDpsBurst, get = getDpsLigado },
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

TabEggs:CreateSection(tr("Abrir estrela", "Open star"))

TabEggs:CreateDropdown({
	Name = tr("Mundo da estrela", "Star world"),
	Description = tr("Escolha o mundo: a estrela dele começa a girar sozinha.", "Choose the world: its star starts spinning automatically."),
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
	Name = tr("Girar estrela (auto abrir)", "Spin star (auto open)"),
	Description = tr("Abre estrelas do mundo selecionado até faltar moeda ou o inventário encher.", "Opens stars from the selected world until you run out of currency or the inventory fills."),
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
	Name = tr("Girar 1 estrela agora", "Spin 1 star now"),
	Description = tr("Faz um giro manual no mundo selecionado.", "Does one manual spin in the selected world."),
	Callback = function()
		local ae = apiEgg()
		if ae then
			ae.girarUmaVez()
		end
	end,
})

local parEggStatus = TabEggs:CreateParagraph({
	Title = tr("Status do Gacha", "Gacha Status"),
	Text = tr("Aguardando...", "Waiting..."),
})

--[[ ---------- Auto fusão (aba Eggs): pets novos do giro viram comida do pet alvo ---------- ]]

local PLACEHOLDER_PET = tr("(escolha um pet)", "(choose a pet)")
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

TabEggs:CreateSection(tr("Auto Fusão", "Auto Fuse"))

ddPetAlvo = TabEggs:CreateDropdown({
	Name = tr("Pet que ganha XP (alvo do auto fuse)", "Pet that gains XP (auto fuse target)"),
	Description = tr("Escolha o pet que vai comer os personagens tirados ao girar a estrela.", "Choose the pet that will eat the characters pulled when spinning the star."),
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
	Name = tr("Auto fusão (pets novos viram comida)", "Auto fuse (new pets become food)"),
	Description = tr("Cada personagem tirado no giro é fundido no pet escolhido acima (vira XP para ele).", "Every character pulled from a spin is fused into the pet chosen above (becomes XP for it)."),
	CurrentValue = getAutoFusaoLigado(),
	Callback = function(v)
		local ae = apiEgg()
		if ae and ae.setAutoFusao then
			ae.setAutoFusao(v)
		end
	end,
}, "eggAutoFusao")

local parFusaoStatus = TabEggs:CreateParagraph({
	Title = tr("Status da Fusão", "Fusion Status"),
	Text = tr("Aguardando...", "Waiting..."),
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
	Description = tr("Liga/desliga o Auto Trial inteiro (entrar, TP e botão).", "Turns the whole Auto Trial on/off (enter, TP and button)."),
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
	Name = tr("Entrar automaticamente", "Enter automatically"),
	Description = tr("Quando a trial abre, vai até o pad e entra sozinho.", "When the trial opens, walks to the pad and enters by itself."),
	CurrentValue = getTrialConfig("AutoEntrar", true),
	Callback = function(v)
		setTrialConfig("AutoEntrar", v)
	end,
}, "trialEntrar")

local toggleTrialTp = TabTrial:CreateToggle({
	Name = tr("TP embaixo do chão (flutuando)", "TP under the floor (floating)"),
	Description = tr("Vai para debaixo do boss, abaixo do chão da sala, e flutua lá.", "Goes under the boss, below the room floor, and floats there."),
	CurrentValue = getTrialConfig("TPEmbacoDoChao", true),
	Callback = function(v)
		setTrialConfig("TPEmbacoDoChao", v)
	end,
}, "trialTp")

local toggleTrialBotao = TabTrial:CreateToggle({
	Name = tr("Auto pressionar botão", "Auto press button"),
	Description = tr("Aciona sozinho o botão que aparece no trial (a cada 5 waves).", "Automatically triggers the button that appears in the trial (every 5 waves)."),
	CurrentValue = getTrialConfig("AutoBotao", true),
	Callback = function(v)
		setTrialConfig("AutoBotao", v)
	end,
}, "trialBotao")

local toggleTrialPocoes = TabTrial:CreateToggle({
	Name = tr("Ativar poções automáticas na wave escolhida", "Activate automatic potions on the chosen wave"),
	Description = tr(
		"Ao chegar na wave escolhida abaixo, ativa a quantidade escolhida de poções de dano e de Yen — sempre começando pelas de menor duração disponíveis no seu inventário.",
		"When reaching the chosen wave below, activates the chosen amount of damage and Yen potions — always starting with the shortest-duration ones available in your inventory."
	),
	CurrentValue = getTrialConfig("PocoesWave10", true),
	Callback = function(v)
		setTrialConfig("PocoesWave10", v)
	end,
}, "trialPocoes")

local sliderTrialWavePocoes = TabTrial:CreateSlider({
	Name = tr("Wave para ativar as poções", "Wave to activate potions"),
	Range = { 1, 100 },
	Increment = 1,
	CurrentValue = getTrialConfig("WavePocoes", 10),
	Callback = function(v)
		setTrialConfig("WavePocoes", math.clamp(math.floor(tonumber(v) or 10), 1, 100))
	end,
}, "trialWavePocoes")

local sliderTrialQtdDano = TabTrial:CreateSlider({
	Name = tr("Quantidade de poções de dano", "Damage potion quantity"),
	Range = { 1, 100 },
	Increment = 1,
	CurrentValue = getTrialConfig("QuantidadePocoesDano", 1),
	Callback = function(v)
		setTrialConfig("QuantidadePocoesDano", math.clamp(math.floor(tonumber(v) or 1), 1, 100))
	end,
}, "trialQtdDano")

local sliderTrialQtdYen = TabTrial:CreateSlider({
	Name = tr("Quantidade de poções de Yen", "Yen potion quantity"),
	Range = { 1, 100 },
	Increment = 1,
	CurrentValue = getTrialConfig("QuantidadePocoesYen", 1),
	Callback = function(v)
		setTrialConfig("QuantidadePocoesYen", math.clamp(math.floor(tonumber(v) or 1), 1, 100))
	end,
}, "trialQtdYen")

local toggleTrialVoltar = TabTrial:CreateToggle({
	Name = tr("Voltar para onde estava após a trial", "Return to where you were after the trial"),
	Description = tr("Ao terminar a trial, teleporta de volta para a posição em que você estava antes de ir para o lobby (não fica no void).", "When the trial ends, teleports back to the position you were in before going to the lobby (does not stay in the void)."),
	CurrentValue = getTrialConfig("VoltarParaIlha", true),
	Callback = function(v)
		setTrialConfig("VoltarParaIlha", v)
	end,
}, "trialVoltar")

local toggleTrialEquip = TabTrial:CreateToggle({
	Name = tr("Manter personagens equipados na trial", "Keep characters equipped in the trial"),
	Description = tr("Salva o time equipado antes de entrar e re-equipa sozinho se o jogo desequipar os personagens na trial.", "Saves your equipped team before entering and re-equips automatically if the game unequips your characters in the trial."),
	CurrentValue = getTrialConfig("ManterEquipados", true),
	Callback = function(v)
		setTrialConfig("ManterEquipados", v)
	end,
}, "trialEquip")

TabTrial:CreateSlider({
	Name = tr("Profundidade abaixo do chão (studs)", "Depth under the floor (studs)"),
	Range = { 2, 14 },
	Increment = 1,
	CurrentValue = getTrialConfig("Profundidade", 5),
	Callback = function(v)
		setTrialConfig("Profundidade", v)
	end,
}, "trialProfundidade")

local parTrialStatus = TabTrial:CreateParagraph({
	Title = tr("Status do Trial", "Trial Status"),
	Text = tr("Aguardando...", "Waiting..."),
})

table.insert(monitorados, { elem = toggleTrial, get = getTrialLigado })
table.insert(monitorados, { elem = toggleTrialEntrar, get = function() return getTrialConfig("AutoEntrar", true) == true end })
table.insert(monitorados, { elem = toggleTrialTp, get = function() return getTrialConfig("TPEmbacoDoChao", true) == true end })
table.insert(monitorados, { elem = toggleTrialBotao, get = function() return getTrialConfig("AutoBotao", true) == true end })
table.insert(monitorados, { elem = toggleTrialPocoes, get = function() return getTrialConfig("PocoesWave10", true) == true end })
table.insert(monitorados, { elem = toggleTrialVoltar, get = function() return getTrialConfig("VoltarParaIlha", true) == true end })
table.insert(monitorados, { elem = toggleTrialEquip, get = function() return getTrialConfig("ManterEquipados", true) == true end })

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
	ultimoResultado = tr("nenhuma compra ainda", "no purchase yet"),
}

local DESC_SHOP = {
	pot_yen = tr("Yen Boost (5 min): aumenta o Yen ganho em 15% por 5 minutos.", "Yen Boost (5 min): increases Yen earned by 15% for 5 minutes."),
	pot_dmg = tr("DMG Boost (5 min): aumenta o dano em 15% por 5 minutos.", "DMG Boost (5 min): increases damage by 15% for 5 minutes."),
	pot_luck = tr("Luck Boost (5 min): dá +1 de sorte por 5 minutos.", "Luck Boost (5 min): gives +1 Luck for 5 minutes."),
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
			return string.format(tr("%s comprado ✔ — você tem %s (restam %s cristais)", "%s bought ✔ — you have %s (%s trial crystals left)"), nome, tostring(have or "?"), tostring(left or "?"))
		end
		local motivo = tostring(res.reason or "erro")
		if motivo == "poor" then
			local saldo = tonumber(LocalPlayer:GetAttribute("It_timetrial")) or 0
			return string.format(tr("cristais insuficientes — precisa %s, tem %d", "not enough trial crystals — need %s, have %d"), tostring(preco or "?"), saldo)
		elseif motivo == "full" then
			return tr("limite desse item atingido", "limit for this item reached")
		elseif motivo == "max" then
			return tr("já está no nível máximo", "already at max level")
		end
		return tr("não foi possível comprar (", "could not buy (") .. motivo .. ")"
	end
	return tr("não foi possível comprar (", "could not buy (") .. tostring(res) .. ")"
end

local function comprarShopItem(id)
	if shopEstado.processando then
		return
	end
	if not ItemActionRemoto then
		shopEstado.ultimoResultado = tr("ItemAction não encontrado", "ItemAction not found")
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
		shopEstado.ultimoResultado = tr("item desconhecido: ", "unknown item: ") .. tostring(id)
		return
	end
	shopEstado.processando = true
		shopEstado.ultimoResultado = tr("comprando ", "buying ") .. nomeItemShop(entry) .. "..."
	local ok, res = pcall(function()
		return ItemActionRemoto:InvokeServer("trialbuy", id)
	end)
	shopEstado.ultimoResultado = ok and textoRespostaShop(id, res, entry.price) or (tr("erro: ", "error: ") .. tostring(res):sub(1, 100))
	shopEstado.processando = false
end

local function comprarTrialSpeed()
	if shopEstado.processando then
		return
	end
	if not ItemActionRemoto then
		shopEstado.ultimoResultado = tr("ItemAction não encontrado", "ItemAction not found")
		return
	end
	shopEstado.processando = true
	shopEstado.ultimoResultado = tr("comprando melhoria de Trial Speed...", "buying Trial Speed upgrade...")
	local ok, res = pcall(function()
		return ItemActionRemoto:InvokeServer("trialspeed")
	end)
	if ok and type(res) == "table" and res.ok then
		shopEstado.ultimoResultado = string.format(
			tr("Trial Speed comprado ✔ — nível %s (restam %s cristais)", "Trial Speed bought ✔ — level %s (%s trial crystals left)"),
			tostring(res.level or "?"), tostring(res.left or "?")
		)
	elseif ok and type(res) == "table" and res.reason == "poor" then
		local speed = tonumber(LocalPlayer:GetAttribute("TrialSpeed")) or 0
		local prox = ItemDataMod and ItemDataMod.TRIAL_SPEED and ItemDataMod.TRIAL_SPEED[speed + 1]
		shopEstado.ultimoResultado = string.format(
			tr("cristais insuficientes para o próximo Trial Speed%s", "not enough trial crystals for the next Trial Speed%s"),
			prox and (tr(" (precisa ", " (need ") .. tostring(prox.price or "?") .. ")") or ""
		)
	else
		shopEstado.ultimoResultado = tr("não foi possível comprar Trial Speed: ", "could not buy Trial Speed: ")
			.. (ok and (type(res) == "table" and tostring(res.reason or res.ok) or tostring(res)) or tostring(res))
	end
	shopEstado.processando = false
end

TabShop:CreateSection(tr("Loja da Trial (cristais de trial)", "Trial Shop (trial crystals)"))

local parShopStatus = TabShop:CreateParagraph({
	Title = tr("Saldo e compras", "Balance and purchases"),
	Text = tr("Aguardando...", "Waiting..."),
})

if ItemDataMod and ItemDataMod.TRIAL_SHOP then
	for _, entry in ipairs(ItemDataMod.TRIAL_SHOP) do
		local nome = nomeItemShop(entry)
		local desc = DESC_SHOP[entry.id]
			or ((ItemDataMod.byId[entry.give] and tostring(ItemDataMod.byId[entry.give].desc)) or "")
		TabShop:CreateButton({
			Name = string.format(tr("Comprar %s — %d cristais", "Buy %s — %d crystals"), nome, tonumber(entry.price) or 0),
			Description = desc,
			Callback = function()
				comprarShopItem(entry.id)
			end,
		})
	end
else
	TabShop:CreateParagraph({
		Title = tr("Loja", "Shop"),
		Text = tr("ItemData/TRIAL_SHOP não encontrado no cliente.", "ItemData/TRIAL_SHOP not found on the client."),
	})
end

TabShop:CreateSection(tr("Trial Speed (bônus permanente)", "Trial Speed (permanent bonus)"))

local btnTrialSpeed = TabShop:CreateButton({
	Name = tr("Comprar próxima melhoria de Trial Speed", "Buy next Trial Speed upgrade"),
	Description = tr("Trial Speed I: 100 cristais | Trial Speed II: 500 cristais. O servidor cobra o próximo nível e não passa do máximo (2).", "Trial Speed I: 100 crystals | Trial Speed II: 500 crystals. The server charges the next level and does not go past the max (2)."),
	Callback = function()
		comprarTrialSpeed()
	end,
})

--[[ ===================== ABA CONFIGS (abaixo de Shop) ===================== ]]

local NOME_TAB_CONFIGS = tr("Configs", "Settings")
local NOME_INPUT_WEBHOOK = tr("URL do webhook do Discord", "Discord webhook URL")

local TabConfigs = Window:CreateTab({
	Name = NOME_TAB_CONFIGS,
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
if cfg.lang ~= "en" and cfg.lang ~= "pt" then cfg.lang = cfgPersist.lang end
genv.PurpleFarmConfig = cfg

TabConfigs:CreateSection(tr("Idioma do menu", "Menu language"))

TabConfigs:CreateDropdown({
	Name = tr("Idioma do painel", "Panel language"),
	Description = tr("Escolha o idioma dos textos do menu do script.", "Choose the language of the script menu texts."),
	Options = { "Português", "English" },
	CurrentOption = { LANG == "en" and "English" or "Português" },
	MultipleOptions = false,
	SpecialType = nil,
	Callback = function(opt)
		local novo = (opt == "English") and "en" or "pt"
		if novo ~= LANG then
			cfg.lang = novo
			cfgPersist.lang = novo
			task.defer(recriarInterface)
		end
	end,
}, "cfgIdioma")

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
-- O AntiAFK do jogo (PlayerScripts.AntiAFK) escuta UserInputService.InputBegan/
-- InputChanged/TouchTap; 19 min sem input ele dispara AntiAfkRejoin ("Reconectando...").
--
-- IMPORTANTE (Real): o keypress/keyrelease do executor é um input NATIVO do SO e
-- vira no-op quando a janela do Roblox não está focada (isrbxactive() == false) —
-- era por isso que o anti-afk falhava com o jogo em segundo plano (o relógio do
-- jogo chegava a 18:50 e ia reconectar). Usamos primeiro o VirtualInputManager do
-- próprio Roblox (SendKeyEvent), que injeta o input direto no motor e gera
-- InputBegan mesmo sem a janela focada; keypress fica só de fallback.
-- F13/F14 não abrem menu nenhum do Roblox (F9 abre o console de estatísticas).
local VKS_ANTI_AFK = { 0x7C, 0x7D } -- F13, F14
local KEYS_ANTI_AFK = { Enum.KeyCode.F13, Enum.KeyCode.F14 }
local indiceAntiAfk = 0
local ultimoAntiAfk = 0
local function tocarAntiAfk()
	if os.clock() - ultimoAntiAfk < 40 then
		return
	end
	ultimoAntiAfk = os.clock()
	indiceAntiAfk = indiceAntiAfk % #VKS_ANTI_AFK + 1
	local vk = VKS_ANTI_AFK[indiceAntiAfk]
	local keycode = KEYS_ANTI_AFK[indiceAntiAfk]
	local feito = false

	-- 1) VirtualInputManager (motor do Roblox): funciona mesmo com a janela sem foco
	local okVim, vim = pcall(function()
		return game:GetService("VirtualInputManager")
	end)
	if okVim and vim then
		feito = pcall(function()
			vim:SendKeyEvent(true, keycode, false, game)
		end)
		if feito then
			task.delay(0.08, function()
				pcall(function()
					vim:SendKeyEvent(false, keycode, false, game)
				end)
			end)
		end
	end

	-- 2) Fallback: keypress nativo (só funciona com a janela focada)
	if not feito and type(keypress) == "function" and type(keyrelease) == "function" then
		feito = pcall(function()
			keypress(vk)
			task.delay(0.08, function()
				pcall(keyrelease, vk)
			end)
		end)
	end

	-- 3) Último fallback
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

TabConfigs:CreateSection(tr("Utilidades", "Utilities"))

local toggleAntiAfk = TabConfigs:CreateToggle({
	Name = "Anti AFK",
	Description = tr("Aperta uma tecla neutra (F13/F14) a cada ~40s para não tomar AFK/reconexão.", "Presses a neutral key (F13/F14) about every 40s to avoid AFK/reconnect."),
	CurrentValue = cfg.antiAfk == true,
	Callback = function(v)
		cfg.antiAfk = v
		if v then
			ultimoAntiAfk = 0 -- dispara já na próxima verificação
		end
	end,
}, "cfgAntiAfk")

local toggleFog = TabConfigs:CreateToggle({
	Name = tr("Remover névoa (fog)", "Remove fog"),
	Description = tr("Zera o fog e a atmosfera do mapa. Desligar restaura o original.", "Removes the map fog and atmosphere. Turning it off restores the original."),
	CurrentValue = cfg.semFog == true,
	Callback = function(v)
		cfg.semFog = v
		aplicarFog(v)
	end,
}, "cfgSemFog")

TabConfigs:CreateSection(tr("Movimento", "Movement"))

local toggleSpeed = TabConfigs:CreateToggle({
	Name = tr("Aumentar velocidade", "Increase speed"),
	Description = tr("Força o WalkSpeed no valor do slider abaixo.", "Forces WalkSpeed to the slider value below."),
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
	Name = tr("Velocidade (WalkSpeed)", "Speed (WalkSpeed)"),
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
	Name = tr("Pular mais alto", "Jump higher"),
	Description = tr("Aumenta o JumpHeight no valor do slider abaixo.", "Increases JumpHeight to the slider value below."),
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
	Name = tr("Altura do pulo (JumpHeight)", "Jump height (JumpHeight)"),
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
	"QoLUpdate!",
	"100kVisits!",
	"2kLikes!",
	"Release",
	"4kCCU!",
	"SorryForShutdown",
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
		linhas[i] = "- " .. CODIGOS_PARA_RESGATAR[i] .. tr(": aguardando...", ": waiting...")
	end
	mostrar(table.concat(linhas, "\n"))

	local RedeemCode = game:GetService("ReplicatedStorage"):FindFirstChild("RedeemCode")
	for i, codigo in ipairs(CODIGOS_PARA_RESGATAR) do
		local situacao = tr("erro", "error")
		if not RedeemCode then
			situacao = tr("RedeemCode indisponível", "RedeemCode unavailable")
		else
			for _ = 1, 3 do
				local ok, res = pcall(function()
					return RedeemCode:InvokeServer(codigo)
				end)
				if ok and type(res) == "table" then
					if res.ok then
						situacao = tr("resgatado ✔", "redeemed ✔")
						break
					end
					local motivo = res.reason
					if motivo == "used" then
						situacao = tr("já resgatado", "already redeemed")
						break
					elseif motivo == "invalid" then
						situacao = tr("inválido", "invalid")
						break
					elseif motivo == "expired" then
						situacao = tr("expirado", "expired")
						break
					elseif motivo == "fast" or motivo == "loading" then
						situacao = (motivo == "fast") and tr("aguardando o servidor (fast)...", "waiting for the server (fast)...") or tr("dados carregando...", "loading data...")
						task.wait(motivo == "fast" and 1.6 or 2.2)
					else
						situacao = tostring(motivo or tr("erro", "error"))
						break
					end
				else
					situacao = tr("erro: ", "error: ") .. tostring(res)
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

TabConfigs:CreateSection(tr("Códigos", "Codes"))

local botaoCodigos = TabConfigs:CreateButton({
	Name = tr("Coletar todos os códigos", "Collect all codes"),
	Description = string.format(tr("Resgata: %s", "Redeems: %s"), table.concat(CODIGOS_PARA_RESGATAR, ", ")),
	Callback = function()
		task.spawn(coletarCodigos)
	end,
})

parCodigos = TabConfigs:CreateParagraph({
	Title = tr("Códigos", "Codes"),
	Text = string.format(
		tr(
			"Clique em \"Coletar todos os códigos\" para resgatar os %d códigos da lista.",
			"Click \"Collect all codes\" to redeem the %d codes in the list."
		),
		#CODIGOS_PARA_RESGATAR
	),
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

TabConfigs:CreateSection(tr("Webhook (notificações no Discord)", "Webhook (Discord notifications)"))

-- O CreateInput da Luna tem um bug de layout com texto longo: a caixa cresce por
-- cima do título/descrição e a URL fica ilegível. Criamos o elemento pelo Luna só
-- para reservar o espaço na lista e redesenhamos o conteúdo com um TextBox
-- full-width que corta a URL dentro da própria caixa.
local inputWebhook = TabConfigs:CreateInput({
	Name = NOME_INPUT_WEBHOOK,
	Description = tr("Cole a URL do webhook do seu canal do Discord.", "Paste the webhook URL of your Discord channel."),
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
	-- Usa a página da própria aba Configs (evita colisão de nome com a página
	-- "Settings" nativa da Luna quando o idioma é inglês).
	local page = TabConfigs and TabConfigs.Page
	if not page then
		local elements = main and main:FindFirstChild("Elements")
		local inter = elements and elements:FindFirstChild("Interactions")
		page = inter and inter:FindFirstChild(NOME_TAB_CONFIGS)
	end
	if not page then
		return false
	end
	local frame = nil
	for _, c in ipairs(page:GetChildren()) do
		if c:IsA("Frame") and c.Name == NOME_INPUT_WEBHOOK then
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
	titulo.Text = NOME_INPUT_WEBHOOK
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
	desc.Text = tr("Cole a URL do webhook do seu canal (Configurações do canal > Integrações > Webhooks).", "Paste your channel's webhook URL (Channel Settings > Integrations > Webhooks).")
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
	Name = tr("Webhook ligado", "Webhook enabled"),
	Description = tr("Liga/desliga todos os avisos no webhook.", "Turns all webhook notifications on/off."),
	CurrentValue = cfgWebhook.ativo == true,
	Callback = function(v)
		cfgWebhook.ativo = v == true
		notificarMudancaWebhook()
	end,
}, "cfgWebhookAtivo")

local toggleWebhookPets = TabConfigs:CreateToggle({
	Name = tr("Avisar pets míticos / secret", "Notify mythic / secret pets"),
	Description = tr("Manda mensagem quando você tira um pet Mítico+ (rank 5+) ou secret.", "Sends a message when you pull a Mythic+ pet (rank 5+) or a secret pet."),
	CurrentValue = cfgWebhook.pets == true,
	Callback = function(v)
		cfgWebhook.pets = v == true
	end,
}, "cfgWebhookPets")

local toggleWebhookTrial = TabConfigs:CreateToggle({
	Name = tr("Avisar resultado da trial", "Notify trial result"),
	Description = tr("Manda o resultado da trial: vitória/derrota, sala (wave) alcançada, tempo, dano e Yen farmado.", "Sends the trial result: win/loss, room (wave) reached, time, damage and Yen farmed."),
	CurrentValue = cfgWebhook.trial == true,
	Callback = function(v)
		cfgWebhook.trial = v == true
	end,
}, "cfgWebhookTrial")

local toggleWebhookLevel = TabConfigs:CreateToggle({
	Name = tr("Avisar level up do personagem", "Notify character level up"),
	Description = tr("Manda mensagem quando o seu personagem sobe de nível.", "Sends a message when your character levels up."),
	CurrentValue = cfgWebhook.level == true,
	Callback = function(v)
		cfgWebhook.level = v == true
	end,
}, "cfgWebhookLevel")

local botaoTestarWebhook = TabConfigs:CreateButton({
	Name = tr("Enviar teste no webhook", "Send webhook test"),
	Description = tr("Envia uma mensagem de teste com a imagem do banner para confirmar que a URL está certa.", "Sends a test message with the banner image to confirm the URL is correct."),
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
	Title = tr("Status do Webhook", "Webhook Status"),
	Text = tr("Aguardando...", "Waiting..."),
})

table.insert(monitorados, { elem = toggleWebhook, get = function() return cfgWebhook.ativo == true end })
table.insert(monitorados, { elem = toggleWebhookPets, get = function() return cfgWebhook.pets == true end })
table.insert(monitorados, { elem = toggleWebhookTrial, get = function() return cfgWebhook.trial == true end })
table.insert(monitorados, { elem = toggleWebhookLevel, get = function() return cfgWebhook.level == true end })

local API = {
	window = Window,
	tab = Tab,
	tabEggs = TabEggs,
	tabTrial = TabTrial,
	tabConfigs = TabConfigs,
	tabShop = TabShop,
	lang = LANG,
	mudarIdioma = function(novo)
		if (novo == "en" or novo == "pt") and novo ~= LANG then
			cfg.lang = novo
			cfgPersist.lang = novo
			task.defer(recriarInterface)
		end
	end,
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
		trialPocoes = toggleTrialPocoes,
		trialVoltar = toggleTrialVoltar,
		trialEquip = toggleTrialEquip,
		autoQuest = toggleQuest,
		questChao = toggleQuestChao,
		dpsBurst = toggleDpsBurst,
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
		trialWavePocoes = sliderTrialWavePocoes,
		trialQtdDano = sliderTrialQtdDano,
		trialQtdYen = sliderTrialQtdYen,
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
				local alvo = at.estado.boss and ("boss: " .. at.estado.boss.Name) or tr("sem inimigos", "no enemies")
				texto = string.format(
					tr("Na trial | fase: %s | sala: %s | inimigos: %d | %s | %s", "In trial | phase: %s | room: %s | enemies: %d | %s | %s"),
					tostring(at.estado.fase or "?"),
					tostring(at.estado.sala or 0),
					at.estado.inimigos or 0,
					alvo,
					at.estado.alvoFlutuar and tr("flutuando embaixo do chão", "floating under the floor") or tr("fora do chão", "above the floor")
				)
			else
				texto = tr("Fora da trial. ", "Outside the trial. ") .. (at.estado.ligado and tr("Auto Trial armado: entro quando a trial abrir.", "Auto Trial armed: I enter when the trial opens.") or tr("Auto Trial desligado.", "Auto Trial off."))
				if at.estado.retorno then
					texto = texto .. tr(" | voltando para a posição de antes da trial...", " | returning to the position from before the trial...")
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
				texto = tr("Auto Quest desligado.", "Auto Quest off.")
			else
				local sis = e.sistema
				if not sis then
					texto = string.format(tr("Mundo %s: %s", "World %s: %s"), tostring(e.mundo), trStatus(e.status))
				else
					texto = string.format(
						tr("%s | %s | etapa %s/%s%s | %s | %s | %s", "%s | %s | stage %s/%s%s | %s | %s | %s"),
						sis.mundo,
						tostring(e.estadoQuest or "none"),
						tostring(e.stage or "?"),
						tostring(sis.dados and #sis.dados.stages or "?"),
						e.titulo and (" — " .. e.titulo) or "",
						e.progressoTexto ~= "" and trStatus(e.progressoTexto) or "-",
						trStatus(e.status or ""),
						e.dentro and tr("embaixo do chão", "under the floor") or tr("fora do chão", "above the floor")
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
				tr("Mundo: %s | %s | custo: %d %s | saldo: %d %s | inventário: %s | giros: %d | %s", "World: %s | %s | cost: %d %s | balance: %d %s | inventory: %s | spins: %d | %s"),
				nomeDoBannerAtual(),
				e.ligado and tr("GIRANDO", "SPINNING") or tr("parado", "stopped"),
				e.custo or 0,
				tostring(e.moeda or "Yen"),
				e.saldo or 0,
				tostring(e.moeda or "Yen"),
				tostring(e.inventario or "?"),
				e.giros or 0,
				trStatus(e.status or "")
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
				tr("Auto fusão: %s | alvo: %s | comida usada: %d | fusões: %d | última: %s | %s", "Auto fuse: %s | target: %s | food used: %d | fusions: %d | last: %s | %s"),
				(ae.config and ae.config.AutoFusao) and tr("LIGADA", "ON") or tr("desligada", "off"),
				alvo and alvo.rotulo or tr("nenhum selecionado", "none selected"),
				tostring(e.petsComidos or 0),
				tostring(e.fusoes or 0),
				trStatus(e.ultimaFusao or tr("nenhuma ainda", "none yet")),
				trStatus(e.statusFusao or "")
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
					tr("URL: %s | webhook: %s | envios: %d | falhas: %d | último envio: %s | %s", "URL: %s | webhook: %s | sent: %d | failures: %d | last sent: %s | %s"),
					urlWebhookValida(cfgWebhook.url) and tr("configurada ✔", "configured ✔") or tr("NÃO configurada (cole a URL acima)", "NOT configured (paste URL above)"),
					cfgWebhook.ativo == true and tr("LIGADO", "ON") or tr("desligado", "off"),
					tonumber(we.enviadas) or 0,
					tonumber(we.falhas) or 0,
					(we.ultimoEnvio and we.ultimoEnvio ~= "") and tostring(we.ultimoEnvio) or "-",
					trStatus(we.status or "")
				)
			else
				texto = tr("WebhookNotify não está carregado (rode/recarregue o webhook_notify.luau).", "WebhookNotify is not loaded (run/reload webhook_notify.luau).")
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
				tr("Cristais de trial: %d | Trial Speed: %d/%d%s | poções: pot_yen=%d pot_dmg=%d pot_luck=%d | última compra: %s", "Trial crystals: %d | Trial Speed: %d/%d%s | potions: pot_yen=%d pot_dmg=%d pot_luck=%d | last purchase: %s"),
				cristais,
				speed,
				maxSpeed,
				prox and (tr(" (próximo: ", " (next: ") .. tostring(prox.name) .. " — " .. tostring(prox.price) .. tr(" cristais)", " crystals)")) or tr(" (MÁXIMO)", " (MAX)"),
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
end

local okLoad, carregada = pcall(function()
	return loadstring(game:HttpGet(URL_LUNA, true))()
end)
if not okLoad or not carregada then
	warn("[PurpleFarm] Falha ao carregar a Luna: " .. tostring(carregada))
	return
end
Luna = carregada
construir()

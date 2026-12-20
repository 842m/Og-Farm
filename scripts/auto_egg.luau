--[[
    AutoEgg  —  abre estrelas (gacha) do mundo selecionado.
    ---------------------------------------------------------------------------
    Como o gacha do jogo funciona (GachaClient / GachaData):
      * ReplicatedStorage.SummonRF:InvokeServer(quantidade, banner) faz o giro
        (quantidade = 1, ou 3 com GP_multi). Retorna {ok, results={ids},
        levels={...}, chargedYen, soldYen, pity, partial?}.
      * Banners (GachaData.Banners):
          dragon = Dragon Ball  -> 80 Yen    @ EstacaoGacha  (MapaDragonBall)
          naruto = Naruto       -> 300 Yen   @ EstacaoNaruto (MundoNaruto)
          jojo   = JoJo         -> 2500 Yen  @ EstacaoJojo   (Mundo Jojo)
          natal  = Natal        -> 80 Candy  @ EstacaoNatal
      * O servidor recusa o giro com reason="far" se o jogador não estiver perto
        da estação do banner -> o script teleporta para a estação escolhida e
        segura o personagem lá enquanto estiver girando.
      * Atributos do jogador: "Yen"/"Candy" (saldo), "FightersOwned" e "InvMax"
        (inventário), "GP_multi" (giro triplo), "GP_vip" (desconto).
      * A aba Eggs do menu deixa escolher o mundo; ao selecionar, o script já
        começa a girar a estrela daquele mundo (e pode ser desligado no toggle).

    Auto Fusão (aba Eggs):
      * O jogador escolhe um pet alvo (o que ganha XP). A cada giro, os pets
        recém-tirados da estrela viram comida para o alvo:
          PetAction:InvokeServer("fuse", uidAlvo, { uidsDosNovosPets })
        Resposta: {ok=true, gain, used, oldLevel, level, oldLevel...} ou
        {ok=false, reason="max"|"nothing"|...}.
      * Só pets desbloqueados (k ~= 1) e fora do time (e ~= 1) podem ser
        comida; o alvo pode estar equipado/travado (o servidor aceita).
      * Os pets novos são descobertos comparando o atributo "PetsJson" antes
        e depois do giro (o SummonRF não devolve os UIDs).
]]

local CONFIG = {
	Ativo = true,
	Banner = "dragon", -- banner inicial: dragon | naruto | jojo | natal
	Intervalo = 0.4, -- de quanto em quanto tempo o loop confere se já pode girar
	EsperaInicial = 3.0, -- s entre giros (o servidor recusa com "fast" giros mais rápidos que ~3s)
	EsperaMin = 1.0, -- menor espera que o ajuste automático deixa chegar
	EsperaMax = 6.0, -- maior espera do ajuste automático
	PararSemMoeda = false, -- NÃO desliga sozinho se faltar moeda: fica ligado esperando o jogador farmar (mantido por compatibilidade)
	IrParaEstacao = true, -- teleporta para a estação do banner (senão o servidor recusa: "far")
	-- Auto fusão: pets tirados no giro viram comida para o pet alvo escolhido
	AutoFusao = true, -- liga/desliga (salvo em genv.PurpleFarmEggCfg)
	PetAlvoUid = nil, -- UID do pet que ganha XP (salvo em genv.PurpleFarmEggCfg)
	EsperaPetsJson = 2.0, -- tempo máximo esperando os pets novos aparecerem no PetsJson
	LoteFusao = 50, -- máximo de pets por chamada de "fuse"
	Debug = true,
}

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local HttpService = game:GetService("HttpService")

local LocalPlayer = Players.LocalPlayer

local genv = (typeof(getgenv) == "function" and getgenv()) or _G
if genv.AutoEgg and type(genv.AutoEgg.destroy) == "function" then
	pcall(genv.AutoEgg.destroy) -- encerra uma execução anterior, se existir
end

-- preferências do Egg (alvo do auto fuse etc.) salvas entre reloads do script
local persist = genv.PurpleFarmEggCfg
if type(persist) ~= "table" then
	persist = {}
end
genv.PurpleFarmEggCfg = persist
if persist.autoFusao ~= nil then
	CONFIG.AutoFusao = persist.autoFusao == true
end
if type(persist.petAlvo) == "string" and persist.petAlvo ~= "" then
	CONFIG.PetAlvoUid = persist.petAlvo
end
persist.autoFusao = CONFIG.AutoFusao
persist.petAlvo = CONFIG.PetAlvoUid

local SummonRF = ReplicatedStorage:FindFirstChild("SummonRF") or ReplicatedStorage:WaitForChild("SummonRF", 10)
local PetAction = ReplicatedStorage:FindFirstChild("PetAction") or ReplicatedStorage:WaitForChild("PetAction", 10)

local GachaData = nil
do
	local sl = ReplicatedStorage:FindFirstChild("SharedList")
	local mods = sl and sl:FindFirstChild("Modules")
	local gd = mods and mods:FindFirstChild("GachaData")
	if gd then
		local ok, res = pcall(require, gd)
		if ok then
			GachaData = res
		end
	end
end

local NOMES = {
	dragon = "Dragon Ball",
	naruto = "Naruto",
	jojo = "JoJo",
	natal = "Natal (Candy)",
}
local POR_NOME = {}
for k, v in pairs(NOMES) do
	POR_NOME[v] = k
end
local ORDEM = { "dragon", "naruto", "jojo", "natal" }

local estado = {
	ligado = false, -- começa desligado; ligar pelo toggle ou escolhendo o mundo na aba Eggs
	rodando = true,
	banner = CONFIG.Banner,
	giros = 0,
	ultimoResultado = "",
	status = "desligado",
	custo = 0,
	moeda = "Yen",
	saldo = 0,
	inventario = "?",
	semMoedaDesde = nil,
	avisouSemMoeda = false, -- já avisou no console que está sem moeda (continua ligado esperando)
	bloqueadoAte = 0, -- após uma falha, espera até esse relógio para tentar de novo
	ultimoErroLog = 0,
	posto = nil, -- Vector3 da estação (onde o personagem é segurado enquanto gira)
	postoNome = nil,
	proximoGiro = 0, -- relógio mínimo para o próximo giro (cooldown do servidor)
	espera = CONFIG.EsperaInicial, -- espera atual entre giros (se ajusta sozinha: "fast" aumenta, sucesso diminui um pouco)
	fastAvisado = 0,
	-- Auto fusão
	ocupado = false, -- giro/fusão em andamento (evita loop e botão manual ao mesmo tempo)
	petAlvo = CONFIG.PetAlvoUid, -- UID do pet que ganha XP
	fusoes = 0, -- quantas chamadas de fusão deram certo
	petsComidos = 0, -- quantos pets viraram comida
	ultimaFusao = "nenhuma ainda",
	statusFusao = "Auto fusão: escolha o pet que ganha XP na aba Eggs",
}

local function log(mensagem)
	if CONFIG.Debug then
		print("[AutoEgg] " .. mensagem)
	end
end

local function hrp()
	local ch = LocalPlayer.Character
	return ch and ch:FindFirstChild("HumanoidRootPart")
end

--[[ ---------- Pets (PetsJson) e Auto Fusão ---------- ]]

-- Lê a lista de pets do jogador: LocalPlayer:GetAttribute("PetsJson")
-- Cada pet: { u = UID, f = fighter id, l = nível, x = xp, i = investido, e = equipado(1), k = travado(1), n = nome }
local function lerPets()
	local raw = LocalPlayer:GetAttribute("PetsJson")
	if type(raw) ~= "string" or raw == "" then
		return {}
	end
	local ok, res = pcall(function()
		return HttpService:JSONDecode(raw)
	end)
	if ok and type(res) == "table" then
		return res
	end
	return {}
end

local function mapaPets()
	local m = {}
	for _, p in ipairs(lerPets()) do
		if type(p) == "table" and p.u then
			m[p.u] = p
		end
	end
	return m
end

local function nomePet(p)
	local nome = p.n
	if not nome or nome == "" then
		local b = GachaData and GachaData.byId and GachaData.byId[p.f]
		nome = b and b.name or tostring(p.f or "?")
	end
	return tostring(nome)
end

local function descPet(p)
	if not p then
		return "?"
	end
	return string.format("%s Nv%s", nomePet(p), tostring(p.l or 1))
end

-- Lista de pets com rótulo único (para o dropdown da aba Eggs)
local function listarPets()
	local usados = {}
	local lista = {}
	for _, p in ipairs(lerPets()) do
		if type(p) == "table" and p.u then
			local nome = nomePet(p)
			local nivel = tonumber(p.l) or 1
			local rotulo = string.format("%s Nv%d", nome, nivel)
			if usados[rotulo] then
				rotulo = string.format("%s Nv%d · %s", nome, nivel, tostring(p.u):sub(1, 6))
			end
			local n = 1
			while usados[rotulo] do
				n += 1
				rotulo = string.format("%s Nv%d · %s-%d", nome, nivel, tostring(p.u):sub(1, 6), n)
			end
			usados[rotulo] = true
			table.insert(lista, {
				u = p.u,
				f = p.f,
				nome = nome,
				level = nivel,
				xp = tonumber(p.x) or 0,
				equipado = p.e == 1,
				bloqueado = p.k == 1,
				rotulo = rotulo,
			})
		end
	end
	table.sort(lista, function(a, b)
		if a.equipado ~= b.equipado then
			return a.equipado
		end
		if a.level ~= b.level then
			return a.level > b.level
		end
		if a.nome ~= b.nome then
			return a.nome < b.nome
		end
		return a.u < b.u
	end)
	return lista
end

local function petAlvoAtual()
	local uid = estado.petAlvo or CONFIG.PetAlvoUid
	if not uid then
		return nil
	end
	for _, p in ipairs(listarPets()) do
		if p.u == uid then
			return p
		end
	end
	return nil
end

-- Escolhe o pet que ganha XP (uid do pet; nil limpa a escolha)
local function definirPetAlvo(uid)
	if uid == nil then
		estado.petAlvo = nil
		CONFIG.PetAlvoUid = nil
		persist.petAlvo = nil
		estado.statusFusao = "nenhum pet alvo selecionado"
		log("pet alvo limpo")
		return true
	end
	local pets = mapaPets()
	local p = pets[uid]
	if not p then
		return false
	end
	estado.petAlvo = uid
	CONFIG.PetAlvoUid = uid
	persist.petAlvo = uid
	estado.statusFusao = "pet alvo: " .. descPet(p) .. " — os pets novos do giro viram comida para ele"
	log("pet alvo do auto fuse: " .. descPet(p) .. " (" .. tostring(uid):sub(1, 8) .. ")")
	return true
end

local function setAutoFusao(v)
	CONFIG.AutoFusao = v == true
	persist.autoFusao = CONFIG.AutoFusao
	if CONFIG.AutoFusao then
		local p = petAlvoAtual()
		estado.statusFusao = p and ("auto fusão LIGADA — pets novos viram comida para " .. p.rotulo)
			or "auto fusão LIGADA — escolha o pet que ganha XP"
	else
		estado.statusFusao = "auto fusão desligada"
	end
	log("auto fusão: " .. (CONFIG.AutoFusao and "LIGADA" or "desligada"))
end

local function snapshotPets()
	local s = {}
	for _, p in ipairs(lerPets()) do
		if type(p) == "table" and p.u then
			s[p.u] = true
		end
	end
	return s
end

-- Espera os pets novos (que não existiam antes do giro) aparecerem no PetsJson
local function esperarNovosPets(antes, esperados)
	local limite = os.clock() + (CONFIG.EsperaPetsJson or 2.0)
	local novos = {}
	while true do
		novos = {}
		for _, p in ipairs(lerPets()) do
			if type(p) == "table" and p.u and not antes[p.u] then
				table.insert(novos, p)
			end
		end
		if #novos >= (esperados or 1) or os.clock() >= limite then
			break
		end
		task.wait(0.05)
	end
	return novos
end

local function chamarFusao(alvoUid, materiais)
	if not PetAction then
		return false, "PetAction indisponível"
	end
	local ok, res = pcall(function()
		return PetAction:InvokeServer("fuse", alvoUid, materiais)
	end)
	if ok and type(res) == "table" and res.ok then
		return true, res
	end
	local motivo
	if ok and type(res) == "table" then
		motivo = tostring(res.reason or "erro")
	else
		motivo = tostring(res)
	end
	return false, motivo
end

-- Fusão manual/direta: funde os pets de "materiais" (uids ou tabelas de pet) no alvo
local function fundirAgora(alvoUid, materiais)
	alvoUid = alvoUid or estado.petAlvo or CONFIG.PetAlvoUid
	if not alvoUid then
		estado.statusFusao = "escolha o pet que ganha XP na aba Eggs"
		return false, "sem pet alvo"
	end
	local pets = mapaPets()
	local alvo = pets[alvoUid]
	if not alvo then
		estado.statusFusao = "pet alvo não encontrado no inventário — escolha outro na aba Eggs"
		return false, "pet alvo não encontrado"
	end
	if type(materiais) ~= "table" then
		materiais = {}
	end
	local uids = {}
	for _, m in ipairs(materiais) do
		local uid = type(m) == "table" and m.u or m
		if uid and uid ~= alvoUid then
			local mp = pets[uid] or (type(m) == "table" and m or nil)
			-- só pode ser comida se estiver desbloqueado e fora do time
			if type(mp) == "table" and mp.k ~= 1 and mp.e ~= 1 then
				table.insert(uids, uid)
			end
		end
	end
	if #uids == 0 then
		estado.statusFusao = "nenhum pet elegível para virar comida (precisa estar desbloqueado e fora do time)"
		return false, "sem materiais"
	end

	estado.statusFusao = string.format("fundindo %d pet(s) em %s...", #uids, descPet(alvo))
	local lote = math.max(1, CONFIG.LoteFusao or 50)
	local totalGanho, totalUsados = 0, 0
	local nivelAntes = tonumber(alvo.l) or 1
	local nivelDepois = nivelAntes
	local ultimoMotivo = nil
	for i = 1, #uids, lote do
		local pedaco = {}
		for j = i, math.min(i + lote - 1, #uids) do
			table.insert(pedaco, uids[j])
		end
		local ok, res = chamarFusao(alvoUid, pedaco)
		if ok then
			totalGanho += tonumber(res.gain) or 0
			totalUsados += tonumber(res.used_n) or tonumber(res.count) or #pedaco
			nivelDepois = tonumber(res.level) or nivelDepois
			estado.fusoes += 1
		else
			ultimoMotivo = res
			break
		end
	end

	if totalUsados > 0 then
		estado.petsComidos += totalUsados
		local alvoDepois = mapaPets()[alvoUid] or alvo
		local texto = string.format("+%d XP em %s", totalGanho, descPet(alvoDepois))
		if nivelDepois > nivelAntes then
			texto = texto .. string.format(" — subiu para Nv%d!", nivelDepois)
		end
		if ultimoMotivo then
			texto = texto .. " (parcial: " .. tostring(ultimoMotivo) .. ")"
		end
		estado.ultimaFusao = texto
		estado.statusFusao = "fusão: " .. texto
		estado.inventario = tostring(LocalPlayer:GetAttribute("FightersOwned") or "?") .. "/" .. tostring(LocalPlayer:GetAttribute("InvMax") or "?")
		log(string.format(
			"fusão: %d pet(s) viraram comida para %s — +%d XP%s",
			totalUsados,
			descPet(alvoDepois),
			totalGanho,
			nivelDepois > nivelAntes and (" (Nv" .. nivelAntes .. " → Nv" .. nivelDepois .. ")") or ""
		))
		return true, totalGanho
	end

	local msg
	if ultimoMotivo == "max" then
		msg = "pet alvo já está no nível máximo"
	elseif ultimoMotivo == "nothing" then
		msg = "o servidor recusou: os pets de comida precisam estar desbloqueados e fora do time"
	else
		msg = "falhou: " .. tostring(ultimoMotivo)
	end
	estado.statusFusao = msg
	estado.ultimaFusao = "falhou: " .. tostring(ultimoMotivo)
	log("fusão falhou: " .. msg)
	return false, msg
end

-- Recebe os pets recém-tirados do giro e usa todos como comida do pet alvo
local function processarFusao(novos)
	if not CONFIG.AutoFusao then
		estado.statusFusao = "auto fusão desligada"
		return false
	end
	local alvoUid = estado.petAlvo or CONFIG.PetAlvoUid
	if not alvoUid then
		estado.statusFusao = "auto fusão: escolha o pet que ganha XP na aba Eggs"
		return false
	end
	local pets = mapaPets()
	if not pets[alvoUid] then
		estado.statusFusao = "pet alvo não encontrado no inventário — escolha outro na aba Eggs"
		return false
	end
	local usaveis, ignorados = {}, 0
	for _, p in ipairs(novos or {}) do
		if type(p) == "table" and p.u and p.u ~= alvoUid then
			if p.k ~= 1 and p.e ~= 1 then
				table.insert(usaveis, p.u)
			else
				ignorados += 1
			end
		end
	end
	if #usaveis == 0 then
		estado.statusFusao = "nenhum pet novo pôde virar comida" .. (ignorados > 0 and " (travado ou equipado)" or "")
		return false
	end
	return fundirAgora(alvoUid, usaveis)
end

local function infoBanner(banner)
	local b = GachaData and GachaData.Banners and GachaData.Banners[banner]
	local custo = (b and b.cost) or 100
	local moeda = (b and b.currency) or "Yen"
	local estacao = b and b.station or nil
	return b, custo, moeda, estacao
end

-- Acha a estação (âncora) do banner no workspace: Workspace.*.EstacaoX.Ancora
local function acharEstacao(banner)
	local _, _, _, nomeEstacao = infoBanner(banner)
	if not nomeEstacao then
		return nil, nil
	end
	local ok, est = pcall(function()
		return workspace:FindFirstChild(nomeEstacao, true)
	end)
	if not ok or not est then
		return nil, nomeEstacao
	end
	local ancora = est:FindFirstChild("Ancora", true)
	if ancora and ancora:IsA("BasePart") then
		return ancora, nomeEstacao
	end
	for _, d in ipairs(est:GetDescendants()) do
		if d:IsA("BasePart") then
			return d, nomeEstacao
		end
	end
	return nil, nomeEstacao
end

-- Ponto de pé FORA da estrela/ovo do gacha.
-- A âncora fica no CENTRO do modelo da estrela (GokuEgg / Narutoegg / Jojoegg,
-- ~7 studs de largura), então ficar na âncora = dentro da estrela.
-- Aqui escolhemos um lado em volta da âncora (~8 studs, fora do ovo) colado no chão,
-- preferindo o lado de onde o jogador está vindo (normalmente é o lado aberto).
local RAIO_ESTRELA = 8

local function pontoEstacao(ancora)
	local centro = ancora.Position
	local dirs = {}
	local h = hrp()
	if h then
		local dif = Vector3.new(h.Position.X - centro.X, 0, h.Position.Z - centro.Z)
		if dif.Magnitude > 2 then
			table.insert(dirs, dif.Unit)
		end
	end
	for _, d in ipairs({ Vector3.new(0, 0, 1), Vector3.new(1, 0, 0), Vector3.new(-1, 0, 0), Vector3.new(0, 0, -1) }) do
		table.insert(dirs, d)
	end

	local rp = RaycastParams.new()
	rp.FilterType = Enum.RaycastFilterType.Exclude
	local filtros = {}
	local ch = LocalPlayer.Character
	if ch then
		table.insert(filtros, ch)
	end
	local pets = workspace:FindFirstChild("PetsWorld")
	if pets then
		table.insert(filtros, pets)
	end
	rp.FilterDescendantsInstances = filtros

	for _, dir in ipairs(dirs) do
		local base = Vector3.new(centro.X + dir.X * RAIO_ESTRELA, centro.Y + 6, centro.Z + dir.Z * RAIO_ESTRELA)
		local hit = workspace:Raycast(base, Vector3.new(0, -25, 0), rp)
		if hit then
			return Vector3.new(base.X, hit.Position.Y + 3.5, base.Z)
		end
	end
	-- sem chão em volta? fica 8 studs na frente, na altura da âncora
	return Vector3.new(centro.X, centro.Y + 0.5, centro.Z + RAIO_ESTRELA)
end

-- Segura o personagem na estação enquanto estiver girando (Heartbeat, todo frame).
local segurando = true
local conexaoFrame = RunService.Heartbeat:Connect(function()
	if not segurando or not estado.ligado or not CONFIG.Ativo then
		return
	end
	-- A trial sempre tem prioridade no TP: se o AutoTrial está entrando ou dentro
	-- da trial, o AutoEgg não segura o personagem na estação.
	local tpp = genv.TrialTemPrioridade
	if LocalPlayer:GetAttribute("InTrial") == true or (type(tpp) == "function" and tpp()) then
		return
	end
	local posto = estado.posto
	if not posto then
		return
	end
	local h = hrp()
	if not h then
		return
	end
	h.AssemblyLinearVelocity = Vector3.zero
	h.AssemblyAngularVelocity = Vector3.zero
	h.CFrame = CFrame.new(posto)
end)

-- Faz um giro no banner escolhido. Retorna (ok, resultado ou motivo).
-- Se o servidor recusar com "far" (posição ainda não replicou), reafirma o posto
-- e tenta mais uma vez depois de um instante.
local function girar(banner)
	if not SummonRF then
		return false, "SummonRF não encontrado"
	end
	local qtd = (LocalPlayer:GetAttribute("GP_multi") == true) and 3 or 1
	local motivo = "erro"
	for tentativa = 1, 2 do
		local ok, res = pcall(function()
			return SummonRF:InvokeServer(qtd, banner)
		end)
		if ok and type(res) == "table" and res.ok then
			return true, res
		end
		if ok and type(res) == "table" then
			motivo = tostring(res.reason or "erro")
		else
			motivo = tostring(res)
		end
		if motivo ~= "far" or tentativa == 2 then
			return false, motivo
		end
		local h = hrp()
		if h and estado.posto then
			h.AssemblyLinearVelocity = Vector3.zero
			h.CFrame = CFrame.new(estado.posto)
		end
		task.wait(0.45)
	end
	return false, motivo
end

local function formatarResultado(res)
	local nomes = {}
	if type(res.results) == "table" then
		for i, r in ipairs(res.results) do
			local lvl = type(res.levels) == "table" and res.levels[i] or nil
			table.insert(nomes, tostring(r) .. (lvl and (" Nv" .. tostring(lvl)) or ""))
		end
	end
	return table.concat(nomes, ", ")
end

local function atualizarPosto(banner)
	if not CONFIG.IrParaEstacao then
		estado.posto = nil
		estado.postoNome = nil
		return nil
	end
	local ancora, nomeEstacao = acharEstacao(banner)
	estado.postoNome = nomeEstacao
	if ancora then
		estado.posto = pontoEstacao(ancora)
		return estado.posto
	end
	estado.posto = nil
	return nil
end

local function passo()
	if estado.ocupado then
		return -- giro manual/fusão em andamento em outra thread
	end
	if not estado.ligado or not CONFIG.Ativo then
		estado.status = "desligado"
		estado.posto = nil
		return
	end
	-- A trial sempre tem prioridade no TP: enquanto o AutoTrial está indo para o
	-- lobby/entrando na trial ou está dentro dela, o AutoEgg solta o personagem e
	-- pausa. Quando a trial termina, ele volta a girar a estrela sozinho.
	local tpp = genv.TrialTemPrioridade
	if LocalPlayer:GetAttribute("InTrial") == true or (type(tpp) == "function" and tpp()) then
		estado.status = "pausado (trial tem prioridade)"
		estado.posto = nil
		return
	end

	local banner = estado.banner
	local _, custo, moeda = infoBanner(banner)
	estado.custo = custo
	estado.moeda = moeda

	-- 1) Vai para a estação do banner (senão o servidor recusa com "far")
	local posto = atualizarPosto(banner)
	local h = hrp()
	if posto and h and (h.Position - posto).Magnitude > 5 then
		h.AssemblyLinearVelocity = Vector3.zero
		h.CFrame = CFrame.new(posto)
		estado.status = "indo para a estação " .. tostring(estado.postoNome) .. "..."
		return -- espera um tick para a posição chegar no servidor
	end
	if CONFIG.IrParaEstacao and not posto then
		if banner == "natal" then
			estado.status = "Natal desativado neste servidor (NatalRemovido) — sem estação e sem como farmar Candy agora"
		else
			estado.status = "estação " .. tostring(estado.postoNome or "?") .. " não encontrada no mapa"
		end
		return
	end

	-- 2) Confere saldo e inventário
	local saldo = LocalPlayer:GetAttribute(moeda) or 0
	estado.saldo = saldo
	local owned = LocalPlayer:GetAttribute("FightersOwned") or 0
	local invMax = LocalPlayer:GetAttribute("InvMax") or (GachaData and GachaData.INVENTORY_MAX) or 50
	estado.inventario = tostring(owned) .. "/" .. tostring(invMax)

	if owned >= invMax then
		estado.status = "inventário cheio (" .. owned .. "/" .. invMax .. ") — continuo ligado esperando abrir vaga"
		estado.semMoedaDesde = nil
		estado.avisouSemMoeda = false
		return
	end
	if saldo < custo then
		-- NÃO desliga: fica ligado esperando o jogador farmar e gira sozinho quando o saldo chegar.
		estado.status = string.format(
			"sem %s suficiente (precisa %d, tem %d) — aguardando você farmar para girar de novo...",
			moeda, custo, saldo
		)
		estado.semMoedaDesde = estado.semMoedaDesde or os.clock()
		if not estado.avisouSemMoeda then
			estado.avisouSemMoeda = true
			log(string.format(
				"SEM %s: precisa %d, tem %d — continuo LIGADO aguardando você farmar",
				moeda, custo, saldo
			))
		end
		return
	end
	estado.semMoedaDesde = nil
	if estado.avisouSemMoeda then
		estado.avisouSemMoeda = false
		log(string.format("saldo suficiente (%d %s) — voltando a girar!", saldo, moeda))
	end

	-- Cooldown do servidor (reason="fast"): espera até o próximo giro liberado
	local agora = os.clock()
	if agora < (estado.bloqueadoAte or 0) then
		estado.status = string.format("tentando de novo em %.1fs...", estado.bloqueadoAte - agora)
		return
	end
	if agora < estado.proximoGiro then
		estado.status = string.format("cooldown do servidor (fast)... próximo giro em %.1fs", estado.proximoGiro - agora)
		return
	end

	-- 3) Gira a estrela! (e, se o auto fuse estiver ligado, os pets novos viram comida do alvo)
	estado.ocupado = true
	local antes = nil
	local querFundir = CONFIG.AutoFusao and estado.petAlvo ~= nil and PetAction ~= nil
	if querFundir then
		local pets = mapaPets()
		if pets[estado.petAlvo] then
			antes = snapshotPets()
		else
			estado.statusFusao = "pet alvo não encontrado no inventário — escolha outro na aba Eggs"
			querFundir = false
		end
	end

	local ok, res = girar(banner)
	if ok then
		estado.giros += 1
		estado.ultimoResultado = formatarResultado(res)
		estado.status = string.format("giro %d (%s): %s", estado.giros, NOMES[banner] or banner, estado.ultimoResultado)
		estado.proximoGiro = os.clock() + estado.espera
		-- deu certo: tenta apertar um pouquinho o ritmo para achar o mínimo aceito
		estado.espera = math.max(CONFIG.EsperaMin, estado.espera * 0.95)
		if estado.giros <= 3 or estado.giros % 10 == 1 then
			log(string.format("giro %d [%s]: %s (próximo em %.2fs)", estado.giros, banner, estado.ultimoResultado, estado.proximoGiro - os.clock()))
		end
		if querFundir and antes then
			local okf, errf = pcall(function()
				local esperados = type(res.results) == "table" and #res.results or 1
				local novos = esperarNovosPets(antes, esperados)
				processarFusao(novos)
			end)
			if not okf then
				estado.statusFusao = "erro na fusão: " .. tostring(errf)
				log("erro na fusão: " .. tostring(errf))
			end
		end
	elseif tostring(res) == "fast" then
		-- recusado por rápido demais: aumenta a espera e continua ligado
		estado.espera = math.min(CONFIG.EsperaMax, estado.espera * 1.12 + 0.2)
		estado.proximoGiro = os.clock() + estado.espera
		if os.clock() - estado.fastAvisado > 5 then
			estado.fastAvisado = os.clock()
			log(string.format("servidor pediu calma (fast) — esperando %.2fs entre giros", estado.espera))
		end
		estado.status = string.format("cooldown do servidor (fast)... próximo giro em %.1fs", estado.proximoGiro - os.clock())
	else
		-- Nunca desliga sozinho: mostra o motivo e tenta de novo em alguns segundos
		local motivo = tostring(res)
		estado.status = string.format("falhou (%s) — continuo ligado, tento de novo em 2s", motivo)
		estado.bloqueadoAte = os.clock() + 2.0
		if os.clock() - (estado.ultimoErroLog or 0) > 5 then
			estado.ultimoErroLog = os.clock()
			log(string.format("falha no giro [%s]: %s — continuo ligado e tento de novo", banner, motivo))
		end
	end
	estado.ocupado = false
end

local thread = task.spawn(function()
	while estado.rodando do
		local ok, erro = pcall(passo)
		if not ok then
			estado.ocupado = false
			log("Erro no loop: " .. tostring(erro))
			task.wait(1)
		end
		task.wait(CONFIG.Intervalo)
	end
end)

local function alternar()
	estado.ligado = not estado.ligado
	estado.semMoedaDesde = nil
	estado.avisouSemMoeda = false
	estado.bloqueadoAte = 0
	if estado.ligado then
		log("LIGADO — girando a estrela de " .. (NOMES[estado.banner] or estado.banner))
	else
		estado.status = "desligado"
		estado.posto = nil
		log(string.format("DESLIGADO — %d giros feitos", estado.giros))
	end
end

-- Seleciona o mundo/banner e já começa a girar a estrela dele.
local function selecionarBanner(nomeOuKey)
	local key = POR_NOME[nomeOuKey] or (NOMES[nomeOuKey] and nomeOuKey) or nil
	if not key then
		return false
	end
	estado.banner = key
	estado.semMoedaDesde = nil
	estado.avisouSemMoeda = false
	estado.bloqueadoAte = 0
	estado.ligado = true
	local _, custo, moeda, estacao = infoBanner(key)
	log(string.format("Mundo selecionado: %s (banner %s, %d %s por giro, estação %s) — estrela girando!", NOMES[key], key, custo, moeda, tostring(estacao)))
	return true
end

local function girarUmaVez(nomeOuKey)
	if estado.ocupado then
		return false, "ocupado"
	end
	estado.ocupado = true
	local key = POR_NOME[nomeOuKey] or (NOMES[nomeOuKey] and nomeOuKey) or estado.banner
	local okExec, retOk, retRes = pcall(function()
		-- garante que está na estação do banner (fora da estrela, no chão)
		if CONFIG.IrParaEstacao then
			local ancora = acharEstacao(key)
			if ancora then
				local spot = pontoEstacao(ancora)
				local h = hrp()
				if h and (h.Position - spot).Magnitude > 5 then
					h.AssemblyLinearVelocity = Vector3.zero
					h.CFrame = CFrame.new(spot)
					estado.posto = spot
					task.wait(0.6) -- deixa a posição replicar para o servidor
				end
			end
		end
		local antes = nil
		local querFundir = CONFIG.AutoFusao and estado.petAlvo ~= nil and PetAction ~= nil
		if querFundir then
			local pets = mapaPets()
			if pets[estado.petAlvo] then
				antes = snapshotPets()
			else
				estado.statusFusao = "pet alvo não encontrado no inventário — escolha outro na aba Eggs"
				querFundir = false
			end
		end
		local ok, res = girar(key)
		if ok then
			estado.giros += 1
			estado.ultimoResultado = formatarResultado(res)
			estado.status = string.format("giro %d (%s): %s", estado.giros, NOMES[key] or key, estado.ultimoResultado)
			log("giro manual [" .. key .. "]: " .. estado.ultimoResultado)
			if querFundir and antes then
				local esperados = type(res.results) == "table" and #res.results or 1
				local novos = esperarNovosPets(antes, esperados)
				processarFusao(novos)
			end
			return true, res
		end
		estado.status = "falhou: " .. tostring(res)
		log("falha no giro manual [" .. key .. "]: " .. tostring(res))
		return false, res
	end)
	if not estado.ligado then
		estado.posto = nil
	end
	estado.ocupado = false
	if not okExec then
		estado.statusFusao = "erro: " .. tostring(retOk)
		log("erro no giro manual/fusão: " .. tostring(retOk))
		return false, tostring(retOk)
	end
	return retOk, retRes
end

local API = {
	config = CONFIG,
	estado = estado,
	nomes = NOMES,
	ordem = ORDEM,
	ligar = function()
		if not estado.ligado then
			alternar()
		end
	end,
	desligar = function()
		if estado.ligado then
			alternar()
		end
	end,
	alternar = alternar,
	selecionarBanner = selecionarBanner,
	girarUmaVez = girarUmaVez,
	infoBanner = infoBanner,
	-- Auto fusão
	listarPets = listarPets,
	definirPetAlvo = definirPetAlvo,
	petAlvo = petAlvoAtual,
	setAutoFusao = setAutoFusao,
	fundirAgora = fundirAgora,
	destroy = function()
		estado.rodando = false
		estado.ligado = false
		estado.posto = nil
		estado.ocupado = false
		segurando = false
		if conexaoFrame then
			conexaoFrame:Disconnect()
			conexaoFrame = nil
		end
		if thread then
			task.cancel(thread)
			thread = nil
		end
	end,
}

genv.AutoEgg = API

log(string.format(
	"carregado. Banner inicial=%s | SummonRF=%s | PetAction=%s | GachaData=%s | auto fusão=%s | alvo=%s",
	tostring(estado.banner),
	tostring(SummonRF ~= nil),
	tostring(PetAction ~= nil),
	tostring(GachaData ~= nil),
	tostring(CONFIG.AutoFusao),
	tostring(petAlvoAtual() and petAlvoAtual().rotulo or "nenhum")
))

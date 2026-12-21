--[[
    AutoTrial  —  entra na trial sozinho, flutua embaixo do chão (embaixo do boss)
                  batendo nos inimigos sem aparecer, atravessa o portal das salas e
                  aperta o botão que aparece no trial.
    ---------------------------------------------------------------------------
    Como o trial funciona (visto nos scripts do cliente e no jogo):
      * Quando a trial vai começar, o pad "TeleportPad_Green" (TrialLobby, no céu)
        ganha TrialActive = true. O jogador precisa estar a até ~16 studs dele e
        então TrialEnter:InvokeServer() entra na trial ({ok=true} ou reason=far/
        closed/busy/full/already).
      * O servidor manda eventos em ReplicatedStorage.TrialState (phase/room/...).
      * As salas ficam em Workspace.TrialRooms_Novas. Chão em Y≈999 (fundo em 998),
        tamanho 158 x 2 x 168. O servidor desloca as salas ao longo do Z de vez em
        quando — por isso a sala é sempre achada pela posição do inimigo em cima do
        chão da sala, nunca por coordenada fixa.
      * Portal da sala: <sala>.Build.PortalFront (parte "Interior" no vão da porta,
        z = centro da sala - ~80). Quando abre, atravessar leva para a próxima sala.
      * Inimigos das salas são Models com a tag "Alvo" (Alive ~= false). O ataque é
        por distância, então ficar embaixo do chão (logo abaixo do boss) continua
        acertando — e os outros jogadores não veem o personagem.
      * A cada 5 waves aparece um botão no trial (ProximityPrompt "PedestalPrompt"
        no Pedestal.Botao). O script chega perto do botão e chama
        fireproximityprompt(...).
]]

local CONFIG = {
	Ativo = true, -- liga/desliga o Auto Trial inteiro
	AutoEntrar = true, -- entra na trial sozinho quando o pad fica TrialActive
	TPEmbacoDoChao = true, -- flutua embaixo do chão, logo abaixo do boss da sala
	Profundidade = 5, -- studs abaixo do fundo do chão da sala
	SeguirBoss = true, -- acompanha o XZ do inimigo mais forte da sala
	AvancarPortal = true, -- quando a sala fica sem inimigos, encosta no portal para ir para a próxima
	EsperaAntesPortal = 4, -- s sem inimigos para tentar o portal
	IntervaloPortal = 2.5, -- s entre tentativas de encostar no portal
	AutoBotao = true, -- aperta botões (ProximityPrompt / ClickDetector) que aparecem no trial
	VoltarParaIlha = true, -- ao terminar a trial, volta para onde o personagem estava antes
	EsperaVoltar = 1.6, -- s depois de sair da trial antes de teleportar de volta (deixa o servidor terminar a saída)
	TentativasVoltar = 4, -- quantas vezes tenta o TP de volta se o servidor puxar o personagem de novo
	ManterEquipados = true, -- se o jogo desequipar os personagens (pets) ao entrar na trial, re-equipa sozinho
	IntervaloEquip = 0.45, -- s entre checagens dos personagens equipados
	PocoesWave10 = true, -- ao chegar na wave escolhida, usa poções de dano e de Yen (menor duração do inventário)
	WavePocoes = 10, -- wave (sala) em que as poções serão ativadas (1 a 100)
	QuantidadePocoesDano = 1, -- quantas poções de dano ativar na wave escolhida (1 a 100)
	QuantidadePocoesYen = 1, -- quantas poções de Yen ativar na wave escolhida (1 a 100)
	Debug = true, -- logs no console
}

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CollectionService = game:GetService("CollectionService")
local RunService = game:GetService("RunService")
local HttpService = game:GetService("HttpService")

local LocalPlayer = Players.LocalPlayer

local genv = (typeof(getgenv) == "function" and getgenv()) or _G
if genv.AutoTrial and type(genv.AutoTrial.destroy) == "function" then
	pcall(genv.AutoTrial.destroy) -- encerra uma execução anterior, se existir
end

local TrialEnter = ReplicatedStorage:FindFirstChild("TrialEnter") or ReplicatedStorage:WaitForChild("TrialEnter", 10)
local TrialState = ReplicatedStorage:FindFirstChild("TrialState")
local PetAction = ReplicatedStorage:FindFirstChild("PetAction") or ReplicatedStorage:WaitForChild("PetAction", 10)
local TeleportRF = ReplicatedStorage:FindFirstChild("TeleportRF") or ReplicatedStorage:WaitForChild("TeleportRF", 10)
local ItemAction = ReplicatedStorage:FindFirstChild("ItemAction") or ReplicatedStorage:WaitForChild("ItemAction", 10)

local estado = {
	ligado = true,
	rodando = true,
	emTrial = false,
	fase = nil,
	sala = 0,
	inimigos = 0,
	boss = nil, -- Model do inimigo que estamos seguindo
	alvoFlutuar = nil, -- Vector3 onde o personagem está sendo segurado (embaixo do chão)
	pontoChao = nil, -- último ponto embaixo do chão (para voltar depois do portal)
	salaAtual = nil, -- Model da sala atual
	semInimigosDesde = nil,
	ultimaTentativaEntrar = 0,
	ultimoTpLobby = 0,
	portalAte = 0, -- até quando ficar em cima do portal
	portalPos = nil,
	ultimoPortal = 0,
	soltarAte = 0, -- até quando NÃO segurar o personagem (deixa o teleporte do portal agir)
	botaoPos = nil,
	botaoAte = 0,
	botaoAlvo = nil,
	botaoFire = 0,
	ultimoBotao = {}, -- [instancia] = os.clock()
	dentro = false,
	-- Retorno para a posição de antes da trial
	ilhaSalva = nil, -- { cframe = CFrame, world, salvoEm, origem } salva antes de ir para o lobby/entrar na trial
	retorno = nil, -- { cframe = CFrame destino, ate = os.clock() + espera, tentativas = n }
	ultimaPosSegura = nil, -- { cframe, world } última posição em pé (sólida) fora da área da trial
	ultimoChecaPos = 0,
	ultimoResgate = 0,
	-- Manter personagens (pets) equipados durante a trial
	equipSalvos = nil, -- backup dos UIDs do último time equipado (persistido em genv)
	equipZeradoDesde = nil,
	ultimaChecagemEquip = 0,
	equipGuardAte = 0, -- até quando continuar conferindo depois de sair da trial
	-- Poções automáticas na wave 10 (sala 10)
	pocoesWave10Usadas = false,
	pocoesWave10Texto = nil,
}

-- Recupera a posição salva antes da trial (persistida entre reloads do script)
do
	local salvo = genv.PurpleFarmTrialRetorno
	if type(salvo) == "table" and typeof(salvo.cframe) == "CFrame" then
		estado.ilhaSalva = {
			cframe = salvo.cframe,
			world = salvo.world,
			salvoEm = salvo.salvoEm,
			origem = "reload",
		}
	end
	local equipSalvos = genv.PurpleFarmTrialEquip
	if type(equipSalvos) == "table" and #equipSalvos > 0 then
		local copia = {}
		for _, uid in ipairs(equipSalvos) do
			if type(uid) == "string" then
				table.insert(copia, uid)
			end
		end
		if #copia > 0 then
			estado.equipSalvos = copia
		end
	end
end

local function log(mensagem)
	if CONFIG.Debug then
		print("[AutoTrial] " .. mensagem)
	end
end

--[[ ===================== POÇÕES NA WAVE 10 (SALA 10) =====================
    Escolhe, entre as poções do inventário, a de MENOR DURAÇÃO de cada efeito:
      * dano: pot_dmg (10 min), pot_superdmg (15 min), trial_dmg (5 min), tc5_superdmg (5 min)
      * Yen:  pot_yen (10 min), trial_yen (5 min)
    Em empate de duração prefere a de maior efeito (ex.: tc5_superdmg +55% antes de
    trial_dmg +25%). Usa 1 unidade de cada via ItemAction("use", id, 1) uma vez por
    trial, ao chegar na sala/wave 10. ]]

local ItemDataPocoes = nil

local function obterItemDataPocoes()
	if ItemDataPocoes ~= nil then
		return ItemDataPocoes
	end
	local shared = ReplicatedStorage:FindFirstChild("SharedList")
	local lista = shared and shared:FindFirstChild("List")
	local idm = lista and lista:FindFirstChild("ItemData")
	if idm then
		local ok, res = pcall(require, idm)
		if ok and type(res) == "table" then
			ItemDataPocoes = res
		end
	end
	return ItemDataPocoes
end

local function baseDaPocao(item, byId)
	local vistos = {}
	local atual = item
	while type(atual) == "table" do
		if type(atual.boost) == "table" then
			return atual
		end
		local chave = tostring(atual.id)
		if not atual.of or vistos[chave] then
			return nil
		end
		vistos[chave] = true
		atual = byId[atual.of]
	end
	return nil
end

local function listarPocoesDisponiveis()
	local mod = obterItemDataPocoes()
	local resultado = { dano = {}, yen = {} }
	if not mod or type(mod.Items) ~= "table" or type(mod.byId) ~= "table" then
		return resultado
	end
	for _, item in pairs(mod.Items) do
		if type(item) == "table" and item.kind == "potion" and item.id then
			local base = baseDaPocao(item, mod.byId)
			local boost = base and base.boost
			if type(boost) == "table" then
				local categoria, efeito = nil, nil
				if tonumber(boost.Mult_Dano) then
					categoria, efeito = "dano", tonumber(boost.Mult_Dano)
				elseif tonumber(boost.Mult_Yen) then
					categoria, efeito = "yen", tonumber(boost.Mult_Yen)
				end
				if categoria then
					local qtd = tonumber(LocalPlayer:GetAttribute("It_" .. tostring(item.id))) or 0
					if qtd > 0 then
						table.insert(resultado[categoria], {
							id = item.id,
							nome = tostring(item.name or item.id),
							dur = tonumber(item.dur) or math.huge,
							efeito = efeito or 0,
							qtd = qtd,
						})
					end
				end
			end
		end
	end
	for _, listaCat in pairs(resultado) do
		table.sort(listaCat, function(a, b)
			if a.dur ~= b.dur then
				return a.dur < b.dur
			end
			if a.efeito ~= b.efeito then
				return a.efeito > b.efeito
			end
			return tostring(a.id) < tostring(b.id)
		end)
	end
	return resultado
end

local function escolherPocao(categoria)
	local disponiveis = listarPocoesDisponiveis()
	local listaCat = disponiveis[categoria]
	return listaCat and listaCat[1] or nil
end

-- Usa até `quantidade` poções da categoria, começando sempre pelas de menor
-- duração disponíveis no inventário (e, em empate, pela de maior efeito). Se a
-- quantidade pedida for maior que o estoque da primeira, completa com a próxima
-- poção da mesma categoria (ex.: 3 trial_dmg + 2 pot_dmg para pedir 5 de dano).
local function usarPocoesCategoria(categoria, quantidade)
	local pedido = math.floor(tonumber(quantidade) or 1)
	if pedido < 1 then
		pedido = 1
	end
	if pedido > 100 then
		pedido = 100
	end
	local disponiveis = listarPocoesDisponiveis()
	local lista = disponiveis[categoria] or {}
	if #lista == 0 then
		return {}, "sem poção de " .. tostring(categoria) .. " no inventário", pedido
	end
	if not ItemAction then
		return {}, "ItemAction não encontrado", pedido
	end
	local restante = pedido
	local usados = {}
	local erro = nil
	for _, escolha in ipairs(lista) do
		if restante <= 0 then
			break
		end
		local qtdAtual = tonumber(LocalPlayer:GetAttribute("It_" .. tostring(escolha.id))) or escolha.qtd or 0
		if qtdAtual > 0 then
			local pedir = math.min(restante, qtdAtual)
			local ok, res = pcall(function()
				return ItemAction:InvokeServer("use", escolha.id, pedir)
			end)
			if ok and type(res) == "table" and res.ok then
				local usado = tonumber(res.used) or pedir
				if usado < 0 then
					usado = 0
				elseif usado > pedir then
					usado = pedir
				end
				if usado > 0 then
					table.insert(usados, { escolha = escolha, usado = usado, pedido = pedir })
					restante -= usado
				end
				if usado < pedir then
					break
				end
			else
				local motivo
				if not ok then
					motivo = tostring(res)
				elseif type(res) == "table" then
					motivo = tostring(res.reason or res.ok)
				else
					motivo = tostring(res)
				end
				erro = string.format("%s (%s): %s", escolha.nome, tostring(escolha.id), tostring(motivo))
				break
			end
		end
	end
	return usados, erro, restante
end

local function processarPocoesWave10(emTrial)
	if not emTrial then
		estado.pocoesWave10Usadas = false
		return
	end
	if not CONFIG.PocoesWave10 or estado.pocoesWave10Usadas then
		return
	end
	local wave = math.clamp(math.floor(tonumber(CONFIG.WavePocoes) or 10), 1, 100)
	if (tonumber(estado.sala) or 0) ~= wave then
		return
	end
	estado.pocoesWave10Usadas = true
	local qtdDano = math.clamp(math.floor(tonumber(CONFIG.QuantidadePocoesDano) or 1), 1, 100)
	local qtdYen = math.clamp(math.floor(tonumber(CONFIG.QuantidadePocoesYen) or 1), 1, 100)
	log(string.format("Wave %d (sala %d) alcançada — ativando até %d poção(ões) de dano e até %d poção(ões) de Yen (menor duração do inventário)", wave, wave, qtdDano, qtdYen))
	local partes = {}
	for _, info in ipairs({ { "dano", qtdDano }, { "yen", qtdYen } }) do
		local categoria, quantidade = info[1], info[2]
		local usados, erro, faltaram = usarPocoesCategoria(categoria, quantidade)
		if #usados > 0 then
			local totalUsado = 0
			for _, u in ipairs(usados) do
				totalUsado += u.usado
				table.insert(partes, string.format("%dx %s (%s, %ds)", u.usado, u.escolha.nome, tostring(u.escolha.id), u.escolha.dur))
				log(string.format(
					"Wave %d: usei %dx %s (%s) — duração %ds, efeito +%d%%, restam %s",
					wave,
					u.usado,
					u.escolha.nome,
					tostring(u.escolha.id),
					u.escolha.dur,
					math.floor(u.escolha.efeito * 100 + 0.5),
					tostring(LocalPlayer:GetAttribute("It_" .. tostring(u.escolha.id)) or 0)
				))
			end
			if faltaram and faltaram > 0 then
				log(string.format("Wave %d: pedi %d poção(ões) de %s, mas só havia %d no inventário", wave, quantidade, categoria, totalUsado))
				table.insert(partes, string.format("faltaram %d de %s", faltaram, categoria))
			end
		else
			local motivo = erro or "sem poção de " .. categoria .. " no inventário"
			table.insert(partes, motivo)
			log(string.format("Wave %d: %s", wave, tostring(motivo)))
		end
		if erro and #usados > 0 then
			table.insert(partes, erro)
			log(string.format("Wave %d: parou antes do fim: %s", wave, tostring(erro)))
		end
	end
	estado.pocoesWave10Texto = table.concat(partes, " | ")
end

local conns = {}
local function conectar(sinal, fn)
	table.insert(conns, sinal:Connect(fn))
end

--[[ ===================== TRIAL STATE ===================== ]]

if TrialState then
	conectar(TrialState.OnClientEvent, function(a1)
		if type(a1) ~= "table" then
			return
		end
		if a1.phase and a1.phase ~= estado.fase then
			log("TrialState phase=" .. tostring(a1.phase) .. " room=" .. tostring(a1.room))
			estado.fase = a1.phase
		end
		if a1.room ~= nil then
			estado.sala = tonumber(a1.room) or estado.sala
		end
		if a1.result then
			log("TrialState: resultado recebido")
		end
	end)
end

conectar(LocalPlayer:GetAttributeChangedSignal("InTrial"), function()
	local dentro = LocalPlayer:GetAttribute("InTrial") == true
	if dentro ~= estado.emTrial then
		log("InTrial=" .. tostring(dentro))
	end
	estado.emTrial = dentro
end)
estado.emTrial = LocalPlayer:GetAttribute("InTrial") == true

--[[ ===================== FUNÇÕES DO TRIAL ===================== ]]

local function acharPad()
	local ok, pad = pcall(function()
		return workspace:FindFirstChild("TeleportPad_Green", true)
	end)
	if ok then
		return pad
	end
end

local function personagemHRP()
	local ch = LocalPlayer.Character
	return ch and ch:FindFirstChild("HumanoidRootPart")
end

--[[ ===================== MANTER PERSONAGENS (PETS) EQUIPADOS NA TRIAL ===================== ]]

local function petsPorUid()
	local mapa, equipados = {}, {}
	local raw = LocalPlayer:GetAttribute("PetsJson")
	if type(raw) ~= "string" or raw == "" then
		return mapa, equipados
	end
	local ok, pets = pcall(function()
		return HttpService:JSONDecode(raw)
	end)
	if not ok or type(pets) ~= "table" then
		return mapa, equipados
	end
	for _, p in ipairs(pets) do
		if type(p) == "table" and p.u then
			mapa[p.u] = p
			if p.e == 1 then
				table.insert(equipados, p.u)
			end
		end
	end
	return mapa, equipados
end

local function contemUid(lista, valor)
	for _, v in ipairs(lista or {}) do
		if v == valor then
			return true
		end
	end
	return false
end

-- Salva/atualiza o backup dos personagens equipados (o "time" do jogador).
-- É chamado com frequência FORA da trial, então o backup sempre tem o último
-- time equipado mesmo que o jogo desequipe tudo no instante em que a trial começa.
-- Se o jogador ficar sem nenhum personagem equipado fora da trial por alguns
-- segundos (desequipou de propósito), o backup é limpo para respeitar a escolha.
local function salvarEquipados(permitirLimpar)
	if not CONFIG.ManterEquipados then
		return
	end
	if LocalPlayer:GetAttribute("InTrial") == true then
		return
	end
	local _, equipados = petsPorUid()
	if #equipados == 0 then
		estado.equipZeradoDesde = estado.equipZeradoDesde or os.clock()
		if permitirLimpar and os.clock() - estado.equipZeradoDesde >= 2.5 and estado.equipSalvos then
			estado.equipSalvos = nil
			genv.PurpleFarmTrialEquip = nil
			log("nenhum personagem equipado fora da trial — backup de equipamentos limpo")
		end
		return
	end
	estado.equipZeradoDesde = nil
	local igual = estado.equipSalvos and #estado.equipSalvos == #equipados
	if igual then
		for i, uid in ipairs(equipados) do
			if estado.equipSalvos[i] ~= uid then
				igual = false
				break
			end
		end
	end
	if igual then
		return
	end
	estado.equipSalvos = equipados
	genv.PurpleFarmTrialEquip = equipados
	log("personagens equipados salvos: " .. tostring(#equipados))
end

local function limparEquipadosSalvos()
	estado.equipSalvos = nil
	genv.PurpleFarmTrialEquip = nil
end

-- Se o jogo desequipar os personagens (ao entrar/ficar na trial), re-equipa os
-- que estavam equipados antes usando PetAction:InvokeServer("equip", uid).
local function garantirEquipados(forcar)
	if not CONFIG.ManterEquipados or not PetAction then
		return
	end
	local alvos = estado.equipSalvos
	if not alvos or #alvos == 0 then
		return
	end
	local agora = os.clock()
	if not forcar and agora - (estado.ultimaChecagemEquip or 0) < (CONFIG.IntervaloEquip or 0.45) then
		return
	end
	estado.ultimaChecagemEquip = agora

	local mapa, equipados = petsPorUid()
	if next(mapa) == nil then
		return
	end
	local faltando = {}
	for _, uid in ipairs(alvos) do
		local p = mapa[uid]
		if p and p.e ~= 1 then
			table.insert(faltando, uid)
		end
	end
	if #faltando == 0 then
		return
	end

	local maxEq = tonumber(LocalPlayer:GetAttribute("MaxEquipped")) or 3
	-- Se o time estiver cheio com outros personagens (que não são os salvos),
	-- desequipa um intruso primeiro para abrir vaga (equipar com time cheio troca sozinho).
	if #equipados >= maxEq then
		for _, uidEq in ipairs(equipados) do
			if not contemUid(alvos, uidEq) then
				local ok, res = pcall(function()
					return PetAction:InvokeServer("unequip", uidEq)
				end)
				log(string.format(
					"trial: personagem extra equipado (%s) saindo para abrir vaga — ok=%s",
					tostring(uidEq):sub(1, 8), tostring(ok)
				))
				return -- reavalia na próxima checagem
			end
		end
		return -- time cheio só com os salvos: não há como equipar mais
	end

	for _, uid in ipairs(faltando) do
		if #equipados >= maxEq then
			break
		end
		local ok, res = pcall(function()
			return PetAction:InvokeServer("equip", uid)
		end)
		local sucesso = ok and res ~= false and not (type(res) == "table" and res.ok == false)
		if sucesso then
			table.insert(equipados, uid)
			local p = mapa[uid]
			log(string.format(
				"trial: personagem desequipado pelo jogo — re-equipando %s (%s)",
				tostring(p and (p.n or p.f) or "?"), tostring(uid):sub(1, 8)
			))
		else
			local motivo = ok and type(res) == "table" and tostring(res.reason or res.ok) or tostring(res)
			log("trial: falha ao re-equipar " .. tostring(uid):sub(1, 8) .. " -> " .. motivo)
			break
		end
		task.wait(0.35)
	end
end

--[[ ===================== VOLTAR PARA A POSIÇÃO DE ANTES DA TRIAL ===================== ]]

local function posNaAreaTrial(pos)
	-- lobby da trial (X≈31500, Y≈1000) e salas (X≈33000, Y≈999) ficam nessa região
	return pos.X > 31000 or pos.Y > 600
end

-- Descobre o mundo (1=Dragon, 2=Naruto, 3=JoJo, 5=One Piece, 6=Natal) pela posição,
-- igual ao currentIsland do TeleportClient. Usado quando o atributo World está como
-- 4 (trial/céu) por causa da trial.
local function inferirMundo(pos)
	if not pos then
		return nil
	end
	if pos.Y > 500 then
		return 4
	end
	if pos.X > 11000 and pos.X < 19000 then
		return 6
	end
	if pos.Z < -4000 then
		return 3
	end
	if pos.X < -6000 then
		return 5
	end
	if pos.X > 2500 then
		return 2
	end
	return 1
end

local function mundoDoPonto(cframe)
	local attr = LocalPlayer:GetAttribute("World")
	local mundo = tonumber(attr)
	if cframe and cframe.Position then
		if mundo == nil or mundo == 4 then
			local inf = inferirMundo(cframe.Position)
			if inf then
				mundo = inf
			end
		end
	end
	return mundo
end

local function limparIlhaSalva()
	estado.ilhaSalva = nil
	genv.PurpleFarmTrialRetorno = nil
end

local function salvarIlha(cframe, origem)
	if estado.ilhaSalva then
		return
	end
	local mundo = mundoDoPonto(cframe)
	estado.ilhaSalva = {
		cframe = cframe,
		world = mundo,
		salvoEm = os.clock(),
		origem = origem or "?",
	}
	genv.PurpleFarmTrialRetorno = estado.ilhaSalva
	log(string.format(
		"posição de antes da trial salva (%s): %.0f,%.0f,%.0f (World=%s)",
		tostring(origem or "?"),
		cframe.Position.X,
		cframe.Position.Y,
		cframe.Position.Z,
		tostring(mundo)
	))
end

-- Guarda a última posição em pé (em chão sólido) fora da área da trial
local function guardarPosicaoSegura(hrp)
	local ch = LocalPlayer.Character
	local hum = ch and ch:FindFirstChildOfClass("Humanoid")
	if not hrp or not hum then
		return
	end
	if LocalPlayer:GetAttribute("InTrial") == true then
		return
	end
	local pos = hrp.Position
	if posNaAreaTrial(pos) then
		return
	end
	if hum.FloorMaterial == Enum.Material.Air then
		return
	end
	estado.ultimaPosSegura = {
		cframe = hrp.CFrame,
		world = LocalPlayer:GetAttribute("World"),
		salvoEm = os.clock(),
	}
end

-- Salva a melhor posição disponível para voltar depois da trial:
-- se estiver embaixo do chão (ex.: AutoQuest) ou sem chão por perto, usa a última
-- posição em pé; se estiver no chão (ou flutuando na estação do AutoEgg), usa a atual.
local function salvarMelhorPosicao(origem)
	local hrp = personagemHRP()
	if not hrp then
		return
	end
	local pos = hrp.Position
	local ch = LocalPlayer.Character
	local hum = ch and ch:FindFirstChildOfClass("Humanoid")
	if posNaAreaTrial(pos) then
		if estado.ultimaPosSegura then
			salvarIlha(estado.ultimaPosSegura.cframe, origem .. " (última posição segura)")
		end
		return
	end
	local rp = RaycastParams.new()
	rp.FilterType = Enum.RaycastFilterType.Exclude
	if ch then
		rp.FilterDescendantsInstances = { ch }
	end
	local hitBaixo = workspace:Raycast(pos, Vector3.new(0, -8, 0), rp)
	local noChao = hum ~= nil and hum.FloorMaterial ~= Enum.Material.Air
	if noChao or hitBaixo then
		salvarIlha(hrp.CFrame, origem)
	elseif estado.ultimaPosSegura then
		salvarIlha(estado.ultimaPosSegura.cframe, origem .. " (última posição segura)")
	else
		salvarIlha(hrp.CFrame, origem)
	end
end

-- Teleporta de volta para a posição salva assim que o tempo de espera passar.
-- Confere se chegou; se o servidor/algum script puxar de volta, tenta de novo.
local function processarRetorno()
	local r = estado.retorno
	if not r then
		return
	end
	if LocalPlayer:GetAttribute("InTrial") == true then
		estado.retorno = nil
		return
	end
	local agora = os.clock()
	if agora < r.ate then
		return
	end
	local hrp = personagemHRP()
	if not hrp then
		return
	end
	-- Primeiro sai da trial/lobby pelo caminho de verdade do jogo (TeleportRF no mundo salvo).
	-- Sem isso o servidor fica puxando o jogador de volta para o lobby da trial (31500, 1004, 45)
	-- quando ele tenta voltar por CFrame.
	if not r.usouTeleport and r.world and r.world ~= 4 and TeleportRF then
		local mundoAtual = tonumber(LocalPlayer:GetAttribute("World"))
		local naArea = posNaAreaTrial(hrp.Position)
		if mundoAtual ~= r.world or naArea then
			r.usouTeleport = true
			local ok, res = pcall(function()
				return TeleportRF:InvokeServer(r.world)
			end)
			log(string.format(
				"voltando para o mundo %s pelo teleporte do jogo (TeleportRF) — ok=%s",
				tostring(r.world), tostring(ok)
			))
			r.ate = agora + 1.1 -- espera o teleporte do servidor assentar antes de ajustar o ponto exato
			return
		end
		r.usouTeleport = true
	end
	if (hrp.Position - r.cframe.Position).Magnitude <= 3 then
		if r.confirmou then
			-- ficou parado no destino na checagem anterior e continua aqui: chegou de verdade
			log(string.format(
				"voltou para a posição exata de antes da trial: %.1f,%.1f,%.1f (World=%s%s)",
				hrp.Position.X, hrp.Position.Y, hrp.Position.Z,
				tostring(LocalPlayer:GetAttribute("World")),
				(r.world and LocalPlayer:GetAttribute("World") ~= r.world) and (" / salvo=" .. tostring(r.world)) or ""
			))
			estado.retorno = nil
			limparIlhaSalva()
		else
			-- confirma de novo daqui a 0.6s (caso o servidor ainda esteja terminando de tirar da trial)
			r.confirmou = true
			r.ate = agora + 0.6
		end
		return
	end
	r.confirmou = false
	local maxTentativas = CONFIG.TentativasVoltar or 4
	if r.tentativas >= maxTentativas then
		log("não conseguiu voltar para a posição anterior (tentativas esgotadas).")
		estado.retorno = nil
		limparIlhaSalva()
		return
	end
	r.tentativas += 1
	hrp.AssemblyLinearVelocity = Vector3.zero
	hrp.AssemblyAngularVelocity = Vector3.zero
	hrp.CFrame = r.cframe
	log(string.format(
		"voltando para a posição de antes da trial (%.0f,%.0f,%.0f) — tentativa %d/%d",
		r.cframe.Position.X, r.cframe.Position.Y, r.cframe.Position.Z, r.tentativas, maxTentativas
	))
	r.ate = agora + 0.6
end

-- Segurança: se o personagem ficar preso nas salas da trial já fora da trial
-- (ex.: script recarregado no meio da trial, sem posição salva), leva para o lobby.
local function resgatarPresoNaTrial()
	local hrp = personagemHRP()
	if not hrp then
		return
	end
	local pos = hrp.Position
	if not posNaAreaTrial(pos) then
		return
	end
	-- O lobby da trial fica em X≈31500 (o jogo às vezes devolve o jogador para lá
	-- ao terminar a trial, ex.: z≈45). Só é "preso" quem está nas salas (X>32000).
	if pos.X < 32000 and pos.Y < 1500 then
		return
	end
	local pad = acharPad()
	if pad then
		local dPad = (Vector2.new(pos.X, pos.Z) - Vector2.new(pad.Position.X, pad.Position.Z)).Magnitude
		if dPad < 70 then
			return -- ainda está no lobby da trial, tudo certo
		end
	end
	local agora = os.clock()
	if agora - (estado.ultimoResgate or 0) < 2 then
		return
	end
	estado.ultimoResgate = agora
	local destino
	if pad then
		destino = Vector3.new(pad.Position.X, pad.Position.Y + 4.5, pad.Position.Z + 4)
	else
		destino = Vector3.new(31500, 1004.5, -44)
	end
	hrp.AssemblyLinearVelocity = Vector3.zero
	hrp.AssemblyAngularVelocity = Vector3.zero
	hrp.CFrame = CFrame.new(destino)
	log(string.format(
		"personagem estava preso na área da trial fora da trial (%.0f,%.0f,%.0f) — levando para o lobby da trial",
		pos.X, pos.Y, pos.Z
	))
end

--[[ PRIORIDADE DE TP: a trial sempre vem primeiro.
    Enquanto isto for true, AutoEgg e AutoQuest ficam pausados (não seguram nem
    teleportam o personagem). Fica true quando:
      * o AutoTrial está ligado e o personagem está na trial (InTrial = true); ou
      * o AutoTrial está ligado com AutoEntrar e a trial abriu (pad TrialActive) —
        ou seja, o AutoTrial está indo para o lobby / entrando na trial.
    Depois que a trial acaba (InTrial = false e pad fechado) volta a false e o
    AutoEgg retoma de onde estava. ]]
local function trialTemPrioridade()
	-- Na trial ou voltando para a posição de antes da trial: prioridade máxima
	-- (AutoEgg e AutoQuest ficam pausados para não puxar o personagem para outro lugar).
	if LocalPlayer:GetAttribute("InTrial") == true then
		return true
	end
	if estado.retorno ~= nil or estado.emTrial then
		return true
	end
	if not estado.ligado or not CONFIG.Ativo then
		return false
	end
	if CONFIG.AutoEntrar then
		local pad = acharPad()
		if pad and pad:GetAttribute("TrialActive") == true then
			return true
		end
	end
	return false
end
genv.TrialTemPrioridade = trialTemPrioridade

-- Acha a sala do trial (Model filho de TrialRooms_Novas) dona da posição XZ.
local function salaPorPosicao(pos)
	local raiz = workspace:FindFirstChild("TrialRooms_Novas")
	if not raiz then
		return nil, nil
	end
	for _, sala in ipairs(raiz:GetChildren()) do
		local build = sala:FindFirstChild("Build")
		local floor = build and build:FindFirstChild("Floor")
		if floor and floor:IsA("BasePart") then
			local fp, fs = floor.Position, floor.Size
			if math.abs(pos.X - fp.X) <= fs.X / 2 and math.abs(pos.Z - fp.Z) <= fs.Z / 2 then
				return sala, floor
			end
		end
	end
	return nil, nil
end

-- Inimigos (tag "Alvo") que estão dentro das salas do trial, mais forte primeiro.
local function inimigosTrial()
	local lista = {}
	local raiz = workspace:FindFirstChild("TrialRooms_Novas")
	if not raiz then
		return lista
	end
	for _, e in ipairs(CollectionService:GetTagged("Alvo")) do
		if e:IsA("Model") and e:GetAttribute("Alive") ~= false then
			local p = e:FindFirstChild("HumanoidRootPart") or e.PrimaryPart
			if p then
				local sala = salaPorPosicao(p.Position)
				if sala then
					local mh = e:FindFirstChild("MaxHealth")
					local hh = e:FindFirstChild("Health")
					table.insert(lista, {
						modelo = e,
						raiz = p,
						sala = sala,
						max = mh and mh.Value or 1000,
						hp = hh and hh.Value or 0,
					})
				end
			end
		end
	end
	table.sort(lista, function(a, b)
		return a.max > b.max
	end)
	return lista
end

-- Ponto embaixo do chão, logo abaixo do inimigo (limitado aos limites da sala).
local function calcularPontoEmbaco(posInimigo)
	local sala, floor = salaPorPosicao(posInimigo)
	if not floor then
		return nil, nil
	end
	local fp, fs = floor.Position, floor.Size
	local margem = 8
	local x = math.clamp(posInimigo.X, fp.X - fs.X / 2 + margem, fp.X + fs.X / 2 - margem)
	local z = math.clamp(posInimigo.Z, fp.Z - fs.Z / 2 + margem, fp.Z + fs.Z / 2 - margem)
	local fundoDoChao = fp.Y - fs.Y / 2
	return Vector3.new(x, fundoDoChao - CONFIG.Profundidade, z), sala
end

-- Parte "Interior" do portal da frente da sala (vão da porta para a próxima sala).
local function acharPortal(sala)
	if not sala then
		return nil
	end
	local build = sala:FindFirstChild("Build")
	if not build then
		return nil
	end
	for _, nome in ipairs({ "PortalFront", "PortalBack" }) do
		local portal = build:FindFirstChild(nome)
		if portal then
			local interior = portal:FindFirstChild("Interior")
			if interior and interior:IsA("BasePart") then
				return interior, portal
			end
		end
	end
end

local function tentarEntrar()
	local pad = acharPad()
	if not pad or pad:GetAttribute("TrialActive") ~= true then
		return
	end
	if LocalPlayer:GetAttribute("InTrial") == true then
		return
	end
	local agora = os.clock()
	if agora - estado.ultimaTentativaEntrar < 1.2 then
		return
	end

	local hrp = personagemHRP()
	local posPad = pad.Position

	-- Garante que o backup dos personagens equipados está atualizado antes de ir para a trial
	salvarEquipados(false)

	-- Precisa estar perto do pad (<= 16 studs na horizontal) para o menu abrir.
	if hrp then
		local dist = (Vector2.new(hrp.Position.X, hrp.Position.Z) - Vector2.new(posPad.X, posPad.Z)).Magnitude
		if dist > 10 then
			-- Salva onde o jogador estava ANTES de ir para o lobby da trial
			if CONFIG.VoltarParaIlha and not estado.ilhaSalva then
				salvarMelhorPosicao("antes de ir ao lobby da trial")
			end
			if agora - estado.ultimoTpLobby >= 0.8 then
				estado.ultimoTpLobby = agora
				log(string.format("Longe do pad da trial (%.0f studs) — indo para o lobby (%.0f,%.0f,%.0f)", dist, posPad.X, posPad.Y, posPad.Z))
				hrp.AssemblyLinearVelocity = Vector3.zero
				hrp.CFrame = CFrame.new(posPad.X, posPad.Y + 4.5, posPad.Z + 4)
			end
			return
		end
		-- Já está perto do pad: garante que tem uma posição salva (de antes do lobby)
		if CONFIG.VoltarParaIlha and not estado.ilhaSalva then
			salvarMelhorPosicao("antes de entrar na trial")
		end
	end

	estado.ultimaTentativaEntrar = agora
	local ok, res = pcall(function()
		return TrialEnter:InvokeServer()
	end)
	if ok and type(res) == "table" then
		log(string.format("TrialEnter: InvokeServer() -> ok=%s reason=%s", tostring(res.ok), tostring(res.reason)))
	else
		log("TrialEnter: InvokeServer() -> ok=" .. tostring(ok) .. " retorno=" .. tostring(res))
	end
end

-- Botões que aparecem no trial: ProximityPrompt (ex.: Pedestal.Botao.PedestalPrompt
-- a cada 5 waves) e ClickDetector. Ignora o prompt da loja do trial.
local function procurarBotao()
	if not CONFIG.AutoBotao then
		return
	end
	local raizes = {}
	for _, nm in ipairs({ "TrialRooms_Novas", "TrialRuntime" }) do
		local r = workspace:FindFirstChild(nm)
		if r then
			table.insert(raizes, r)
		end
	end
	local agora = os.clock()
	for _, raiz in ipairs(raizes) do
		for _, d in ipairs(raiz:GetDescendants()) do
			local candidato, partePai = nil, nil
			if d:IsA("ProximityPrompt") and d.Enabled and d.Parent and d.Parent:IsA("BasePart") then
				if not string.find(string.lower(d.Name), "loja") then
					candidato, partePai = d, d.Parent
				end
			elseif d:IsA("ClickDetector") and d.Parent and d.Parent:IsA("BasePart") then
				candidato, partePai = d, d.Parent
			end
			if candidato then
				local ult = estado.ultimoBotao[candidato] or 0
				if agora - ult >= 1.5 then
					estado.ultimoBotao[candidato] = agora
					estado.botaoAlvo = candidato
					estado.botaoPos = partePai.Position + Vector3.new(0, 5, 5)
					estado.botaoAte = agora + 1.1
					estado.botaoFire = agora + 0.25
					log("Botão ativo encontrado: " .. tostring(candidato:GetFullName()) .. " — indo acionar")
				end
			end
		end
	end
end

local function dispararBotao()
	if not estado.botaoAlvo or os.clock() < estado.botaoFire then
		return
	end
	local alvo = estado.botaoAlvo
	estado.botaoAlvo = nil
	estado.botaoFire = 0
	local ok, err
	if alvo:IsA("ProximityPrompt") then
		if typeof(fireproximityprompt) == "function" then
			ok, err = pcall(function()
				fireproximityprompt(alvo)
			end)
		else
			ok, err = false, "fireproximityprompt indisponível"
		end
	else
		if typeof(fireclickdetector) == "function" then
			ok, err = pcall(function()
				fireclickdetector(alvo)
			end)
		else
			ok, err = false, "fireclickdetector indisponível"
		end
	end
	log(string.format("%s -> ok=%s%s", alvo.ClassName, tostring(ok), ok and "" or (" err=" .. tostring(err))))
end

--[[ ===================== LOOP DE ESTADO (10x por segundo) ===================== ]]

local function passo()
	local agora = os.clock()

	-- 0) Detecta entrada/saída da trial (mesmo se o AutoTrial for desligado no meio)
	local emTrial = LocalPlayer:GetAttribute("InTrial") == true
	if emTrial ~= estado.emTrial then
		if emTrial then
			log("Entrou na trial!")
			estado.sala = 0
			estado.pocoesWave10Usadas = false
			estado.pocoesWave10Texto = nil
			estado.salaAtual = nil
			estado.pontoChao = nil
			estado.alvoFlutuar = nil
			estado.semInimigosDesde = nil
			estado.portalPos = nil
			estado.portalAte = 0
			estado.botaoPos = nil
			estado.botaoAte = 0
			estado.botaoAlvo = nil
			estado.soltarAte = 0
			estado.retorno = nil
			if CONFIG.VoltarParaIlha and not estado.ilhaSalva and estado.ultimaPosSegura then
				salvarIlha(estado.ultimaPosSegura.cframe, "entrada na trial (última posição segura)")
			end
		else
			log("Saiu da trial.")
			estado.pocoesWave10Usadas = false
			estado.alvoFlutuar = nil
			estado.pontoChao = nil
			estado.salaAtual = nil
			estado.semInimigosDesde = nil
			estado.portalPos = nil
			estado.portalAte = 0
			estado.botaoPos = nil
			estado.botaoAte = 0
			estado.botaoAlvo = nil
			estado.soltarAte = 0
			estado.dentro = false
			estado.equipGuardAte = os.clock() + 4 -- continua conferindo os equipados por uns segundos
			if CONFIG.VoltarParaIlha then
				local destino = estado.ilhaSalva and estado.ilhaSalva.cframe or nil
				local deOnde = "posição salva antes da trial"
				if not destino then
					-- sem posição salva (ex.: script recarregado no meio da trial): volta para o lobby
					local pad = acharPad()
					if pad then
						destino = CFrame.new(pad.Position.X, pad.Position.Y + 4.5, pad.Position.Z + 4)
						deOnde = "lobby da trial (fallback)"
					end
				end
				if destino then
					estado.retorno = {
						cframe = destino,
						world = estado.ilhaSalva and estado.ilhaSalva.world or nil,
						ate = os.clock() + CONFIG.EsperaVoltar,
						tentativas = 0,
					}
					log(string.format(
						"Voltando para %s (%.0f,%.0f,%.0f) em %.1fs",
						deOnde, destino.Position.X, destino.Position.Y, destino.Position.Z, CONFIG.EsperaVoltar
					))
				end
			end
		end
		estado.emTrial = emTrial
	end

	-- Poções automáticas ao chegar na wave 10 (sala 10), mesmo se o AutoTrial estiver desligado
	processarPocoesWave10(emTrial)

	-- guarda de vez em quando a última posição em pé fora da área da trial
	-- e mantém atualizado o backup dos personagens equipados (time do jogador)
	if agora - estado.ultimoChecaPos >= 0.4 then
		estado.ultimoChecaPos = agora
		local h0 = personagemHRP()
		if h0 then
			guardarPosicaoSegura(h0)
		end
		salvarEquipados(not trialTemPrioridade())
	end

	if not estado.ligado or not CONFIG.Ativo then
		estado.alvoFlutuar = nil
		estado.pontoChao = nil
		estado.dentro = false
		if CONFIG.ManterEquipados and LocalPlayer:GetAttribute("InTrial") == true then
			garantirEquipados()
		end
		if estado.retorno then
			processarRetorno()
		end
		return
	end

	-- 1) Entrar na trial quando abrir
	if CONFIG.AutoEntrar and not emTrial then
		tentarEntrar()
	end

	if not emTrial then
		estado.inimigos = 0
		estado.boss = nil
		estado.pontoChao = nil
		estado.alvoFlutuar = nil
		estado.portalPos = nil
		estado.portalAte = 0
		estado.botaoPos = nil
		estado.botaoAte = 0
		estado.botaoAlvo = nil
		estado.dentro = false
		if not estado.retorno and CONFIG.VoltarParaIlha and estado.ilhaSalva then
			local h = personagemHRP()
			if h and posNaAreaTrial(h.Position) then
				-- saiu da trial e ficou na área dela (reload no meio, etc.): agenda a volta
				estado.retorno = {
					cframe = estado.ilhaSalva.cframe,
					world = estado.ilhaSalva.world,
					ate = os.clock() + 0.3,
					tentativas = 0,
				}
			end
		end
		-- Mantém os personagens equipados também no lobby/logo após sair da trial
		if CONFIG.ManterEquipados then
			local agoraEq = os.clock()
			if trialTemPrioridade() then
				estado.equipGuardAte = agoraEq + 4
			end
			if agoraEq < estado.equipGuardAte or trialTemPrioridade() then
				garantirEquipados()
			end
		end
		if estado.retorno then
			processarRetorno()
		elseif CONFIG.VoltarParaIlha then
			resgatarPresoNaTrial()
		end
		return
	end

	-- Dentro da trial: se o jogo desequipar os personagens, re-equipa
	if CONFIG.ManterEquipados then
		estado.equipGuardAte = os.clock() + 4
		garantirEquipados()
	end

	local hrp = personagemHRP()

	-- 2) Inimigos nas salas
	local lista = inimigosTrial()
	estado.inimigos = #lista

	if #lista > 0 and CONFIG.TPEmbacoDoChao then
		local boss = lista[1]
		estado.boss = boss.modelo
		estado.salaAtual = boss.sala
		estado.semInimigosDesde = nil
		estado.portalPos = nil
		if CONFIG.SeguirBoss or not estado.pontoChao then
			local alvo, sala = calcularPontoEmbaco(boss.raiz.Position)
			if alvo then
				if not estado.pontoChao then
					log(string.format("Inimigos na sala (%d): %s — indo para embaixo do chão em (%.0f,%.0f,%.0f)", #lista, boss.modelo.Name, alvo.X, alvo.Y, alvo.Z))
				end
				estado.pontoChao = alvo
				estado.salaAtual = sala
			end
		end
		estado.alvoFlutuar = estado.pontoChao
	else
		estado.boss = nil
		-- sem inimigos na sala
		if estado.semInimigosDesde == nil then
			estado.semInimigosDesde = agora
		end
		-- continua flutuando no último ponto embaixo do chão
		estado.alvoFlutuar = estado.pontoChao

		-- 3) Avançar de sala: encosta no portal da frente quando a sala fica vazia
		if CONFIG.AvancarPortal and estado.pontoChao and hrp then
			if agora - estado.semInimigosDesde >= CONFIG.EsperaAntesPortal and agora - estado.ultimoPortal >= CONFIG.IntervaloPortal then
				-- se a sala atual sumiu/foi trocada, pega a sala onde o personagem está
				local salaChar, floorChar = salaPorPosicao(estado.pontoChao)
				local salaUsar = salaChar or estado.salaAtual
				local interior = acharPortal(salaUsar)
				if interior then
					estado.ultimoPortal = agora
					estado.portalPos = Vector3.new(interior.Position.X, interior.Position.Y + 3.2, interior.Position.Z)
					estado.portalAte = agora + 0.35
					estado.soltarAte = agora + 1.6
					local dist = hrp and (Vector3.new(hrp.Position.X, hrp.Position.Y, hrp.Position.Z) - estado.portalPos).Magnitude or -1
					log(string.format("Sala sem inimigos há %.0fs — encostando no portal %s em (%.0f,%.0f,%.0f) [dist=%.0f]", agora - estado.semInimigosDesde, tostring(salaUsar and salaUsar.Name), estado.portalPos.X, estado.portalPos.Y, estado.portalPos.Z, dist))
					if floorChar then
						-- guarda o ponto embaixo do chão da sala atual para voltar se o portal não abrir
					end
				end
			end
		end
	end

	-- 4) Botão que aparece no trial (ex.: a cada 5 waves)
	procurarBotao()
	dispararBotao()
end

--[[ ===================== SEGURAR O PERSONAGEM (todo frame) ===================== ]]

local function segurarPersonagem()
	if not estado.ligado or not CONFIG.Ativo then
		return
	end
	-- Só segura o personagem DENTRO da trial. Fora dela (inclusive ao voltar
	-- para a ilha) nunca aplica CFrame nenhum — evita ficar preso/flutuando no void.
	if LocalPlayer:GetAttribute("InTrial") ~= true then
		estado.dentro = false
		return
	end
	local agora = os.clock()
	if agora < estado.soltarAte then
		return -- deixa o teleporte do portal agir
	end

	local alvo = nil
	if estado.botaoPos and agora < estado.botaoAte then
		alvo = estado.botaoPos -- pertinho do botão para o prompt valer
	elseif estado.portalPos and agora < estado.portalAte then
		alvo = estado.portalPos -- encostando no portal
	elseif CONFIG.TPEmbacoDoChao and estado.pontoChao then
		alvo = estado.pontoChao -- flutuando embaixo do chão
	end
	if not alvo then
		estado.dentro = false
		return
	end

	local hrp = personagemHRP()
	if not hrp then
		return
	end
	hrp.AssemblyLinearVelocity = Vector3.zero
	hrp.AssemblyAngularVelocity = Vector3.zero
	hrp.CFrame = CFrame.new(alvo)
	estado.dentro = true
end

local conexaoFrame = RunService.Heartbeat:Connect(function()
	local ok, erro = pcall(segurarPersonagem)
	if not ok then
		log("Erro no frame: " .. tostring(erro))
	end
end)

local thread = task.spawn(function()
	while estado.rodando do
		local ok, erro = pcall(passo)
		if not ok then
			log("Erro no loop: " .. tostring(erro))
			task.wait(1)
		end
		task.wait(0.1)
	end
end)

--[[ ===================== API ===================== ]]

local function alternar()
	estado.ligado = not estado.ligado
	if not estado.ligado then
		estado.alvoFlutuar = nil
		estado.pontoChao = nil
		estado.dentro = false
	end
	log(estado.ligado and "LIGADO" or "DESLIGADO")
end

local API = {
	config = CONFIG,
	estado = estado,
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
	salvarEquipados = salvarEquipados,
	garantirEquipados = garantirEquipados,
	limparEquipadosSalvos = limparEquipadosSalvos,
	escolherPocao = escolherPocao,
	listarPocoes = listarPocoesDisponiveis,
	usarPocoesCategoria = usarPocoesCategoria,
	destroy = function()
		estado.rodando = false
		estado.alvoFlutuar = nil
		estado.pontoChao = nil
		estado.dentro = false
		for _, c in ipairs(conns) do
			pcall(function()
				c:Disconnect()
			end)
		end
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

genv.AutoTrial = API

log("carregado. AutoEntrar=" .. tostring(CONFIG.AutoEntrar) .. " TP=" .. tostring(CONFIG.TPEmbacoDoChao) .. " Portal=" .. tostring(CONFIG.AvancarPortal) .. " AutoBotao=" .. tostring(CONFIG.AutoBotao) .. " Pocoes=" .. tostring(CONFIG.PocoesWave10) .. " wave=" .. tostring(CONFIG.WavePocoes) .. " qtdDano=" .. tostring(CONFIG.QuantidadePocoesDano) .. " qtdYen=" .. tostring(CONFIG.QuantidadePocoesYen))

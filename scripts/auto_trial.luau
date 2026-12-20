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
	Debug = true, -- logs no console
}

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CollectionService = game:GetService("CollectionService")
local RunService = game:GetService("RunService")

local LocalPlayer = Players.LocalPlayer

local genv = (typeof(getgenv) == "function" and getgenv()) or _G
if genv.AutoTrial and type(genv.AutoTrial.destroy) == "function" then
	pcall(genv.AutoTrial.destroy) -- encerra uma execução anterior, se existir
end

local TrialEnter = ReplicatedStorage:FindFirstChild("TrialEnter") or ReplicatedStorage:WaitForChild("TrialEnter", 10)
local TrialState = ReplicatedStorage:FindFirstChild("TrialState")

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
}

local function log(mensagem)
	if CONFIG.Debug then
		print("[AutoTrial] " .. mensagem)
	end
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
			estado.sala = a1.room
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

--[[ PRIORIDADE DE TP: a trial sempre vem primeiro.
    Enquanto isto for true, AutoEgg e AutoQuest ficam pausados (não seguram nem
    teleportam o personagem). Fica true quando:
      * o AutoTrial está ligado e o personagem está na trial (InTrial = true); ou
      * o AutoTrial está ligado com AutoEntrar e a trial abriu (pad TrialActive) —
        ou seja, o AutoTrial está indo para o lobby / entrando na trial.
    Depois que a trial acaba (InTrial = false e pad fechado) volta a false e o
    AutoEgg retoma de onde estava. ]]
local function trialTemPrioridade()
	if not estado.ligado or not CONFIG.Ativo then
		return false
	end
	if LocalPlayer:GetAttribute("InTrial") == true then
		return true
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

	-- Precisa estar perto do pad (<= 16 studs na horizontal) para o menu abrir.
	if hrp then
		local dist = (Vector2.new(hrp.Position.X, hrp.Position.Z) - Vector2.new(posPad.X, posPad.Z)).Magnitude
		if dist > 10 then
			if agora - estado.ultimoTpLobby >= 0.8 then
				estado.ultimoTpLobby = agora
				log(string.format("Longe do pad da trial (%.0f studs) — indo para o lobby (%.0f,%.0f,%.0f)", dist, posPad.X, posPad.Y, posPad.Z))
				hrp.AssemblyLinearVelocity = Vector3.zero
				hrp.CFrame = CFrame.new(posPad.X, posPad.Y + 4.5, posPad.Z + 4)
			end
			return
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
	if not estado.ligado or not CONFIG.Ativo then
		estado.alvoFlutuar = nil
		estado.dentro = false
		return
	end

	-- 1) Entrar na trial quando abrir
	if CONFIG.AutoEntrar then
		tentarEntrar()
	end

	local emTrial = LocalPlayer:GetAttribute("InTrial") == true
	if emTrial ~= estado.emTrial then
		if emTrial then
			log("Entrou na trial!")
			estado.salaAtual = nil
			estado.pontoChao = nil
			estado.alvoFlutuar = nil
			estado.semInimigosDesde = nil
		else
			log("Saiu da trial.")
			estado.alvoFlutuar = nil
			estado.pontoChao = nil
			estado.salaAtual = nil
			estado.semInimigosDesde = nil
		end
		estado.emTrial = emTrial
	end

	if not emTrial then
		estado.inimigos = 0
		estado.boss = nil
		return
	end

	local agora = os.clock()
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

log("carregado. AutoEntrar=" .. tostring(CONFIG.AutoEntrar) .. " TP=" .. tostring(CONFIG.TPEmbacoDoChao) .. " Portal=" .. tostring(CONFIG.AvancarPortal) .. " AutoBotao=" .. tostring(CONFIG.AutoBotao))

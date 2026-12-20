--[[
    AutoQuest  —  faz a quest do mundo em que o jogador está (DragonBall = 1, Naruto = 2).
    ---------------------------------------------------------------------------
    Como funciona o sistema de quest do jogo (visto em QuestClient / QuestClientNaruto):
      * Mundo 1 (DragonBall): NPC "Bumba" (Workspace.MapaDragonBall.Base.Bumba)
        atributos QuestState / QuestStage / QuestP1 / QuestP2, remoto QuestAction.
        Etapas: Frieza1 x25, Frieza2 x20 + Frieza3 x15, CellJr x10 + Cell x10,
        FriezaBoss x5, GinyuBoss x1 (final -> montaria "super" + emblema "heroi").
      * Mundo 2 (Naruto): NPC "Jiraya" (Workspace.MundoNaruto.Jiraya)
        atributos NQuestState / NQuestStage / NQuestP1 / NQuestP2, remoto QuestActionNaruto.
        Etapas: Ninja1 x25, Ninja2 x15, Ninja3 x20, Ochi x5, Mada x1 (final).
      * Os outros mundos (Jojo = 3, OnePiece = 5, ...) não têm quest no cliente.
      * QuestState: "none" -> falar com o NPC e mandar "accept";
        "active" -> matar os inimigos das etapas (QuestStage = índice da etapa, 0-based;
        QuestP1/QuestP2 = progresso dos objetivos);
        "claim"  -> botão COLETAR -> mandar "claim";
        "return" -> voltar no NPC -> mandar "complete" (entrega a recompensa final);
        "complete" -> quest concluída.

    Como o personagem se move:
      * Enquanto mata os inimigos da etapa o personagem fica FLUTUANDO (seguro, nunca
        cai no void): por padrão embaixo do chão, logo abaixo do inimigo (invisível
        para os outros jogadores; os pets atacam por distância e continuam acertando).
      * Com "Ficar embaixo do chão" desligado ele flutua em cima do chão, do lado do
        inimigo (também nunca cai no void).
      * Quando não há inimigo vivo (esperando nascer / COLETAR) ele CONTINUA flutuando
        no último ponto seguro — o personagem só é solto quando: AutoQuest desligado,
        mundo sem quest, ou quest concluída.
      * Com "Câmera acima do chão" ligada, enquanto está embaixo do chão a câmera fica
        logo acima da superfície olhando o inimigo (senão a visão fica preta embaixo
        do mapa).
]]

local CONFIG = {
	Ativo = true, -- liga/desliga o Auto Quest
	FicarEmbacoDoChao = true, -- flutua embaixo do chão, abaixo do inimigo (invisível)
	Profundidade = 5, -- studs abaixo do chão
	CameraAcimaDoChao = true, -- câmera na superfície enquanto está embaixo do chão
	DistanciaNpc = 5, -- studs na frente do NPC para falar com ele
	IntervaloAcao = 1.5, -- s entre envios do mesmo remoto (accept/claim/complete)
	Debug = true, -- logs no console
}

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CollectionService = game:GetService("CollectionService")
local RunService = game:GetService("RunService")

local LocalPlayer = Players.LocalPlayer

local genv = (typeof(getgenv) == "function" and getgenv()) or _G
if genv.AutoQuest and type(genv.AutoQuest.destroy) == "function" then
	pcall(genv.AutoQuest.destroy) -- encerra uma execução anterior, se existir
end

local SharedList = ReplicatedStorage:WaitForChild("SharedList", 10)
local Modules = SharedList and SharedList:WaitForChild("Modules", 10)

local function carregarModulo(nome)
	if not Modules then
		return nil
	end
	local m = Modules:FindFirstChild(nome)
	if not m then
		return nil
	end
	local ok, res = pcall(require, m)
	if ok then
		return res
	end
	return nil
end

-- Sistemas de quest por mundo (LocalPlayer:GetAttribute("World"))
local SISTEMAS = {
	[1] = {
		mundo = "DragonBall",
		npc = "Bumba",
		remoto = "QuestAction",
		attrEstado = "QuestState",
		attrStage = "QuestStage",
		attrProg = "QuestP",
		dados = carregarModulo("QuestData"),
	},
	[2] = {
		mundo = "Naruto",
		npc = "Jiraya",
		remoto = "QuestActionNaruto",
		attrEstado = "NQuestState",
		attrStage = "NQuestStage",
		attrProg = "NQuestP",
		dados = carregarModulo("QuestDataNaruto"),
	},
}

local estado = {
	ligado = true,
	rodando = true,
	mundo = nil,
	sistema = nil,
	estadoQuest = nil,
	stage = nil,
	titulo = nil,
	progressoTexto = "",
	status = "iniciando...",
	alvo = nil, -- Model do inimigo atual
	alvoNome = nil,
	alvoPos = nil, -- Vector3 da raiz do inimigo (para a câmera)
	holdTarget = nil, -- Vector3 onde o personagem está sendo segurado (flutuando)
	dentro = false, -- está segurando o personagem agora?
	embaixo = false, -- o ponto atual é embaixo do chão?
	camOverride = false,
	ultimaAcao = nil,
	ultimaAcaoEm = 0,
}

local function log(mensagem)
	if CONFIG.Debug then
		print("[AutoQuest] " .. mensagem)
	end
end

local function personagemHRP()
	local ch = LocalPlayer.Character
	return ch and ch:FindFirstChild("HumanoidRootPart")
end

local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude

local function filtrosRaycast(extra)
	local filtros = {}
	local ch = LocalPlayer.Character
	if ch then
		table.insert(filtros, ch)
	end
	for _, nm in ipairs({ "PetsWorld", "AutoAtaquePets_Circulo" }) do
		local x = workspace:FindFirstChild(nm)
		if x then
			table.insert(filtros, x)
		end
	end
	if extra then
		table.insert(filtros, extra)
	end
	return filtros
end

-- Acha o chão abaixo do inimigo: retorna (ySuperficie, pontoEmbaixo, pontoEmCima)
local function pontosDoInimigo(posInimigo, modeloInimigo)
	rayParams.FilterDescendantsInstances = filtrosRaycast(modeloInimigo)
	local origem = Vector3.new(posInimigo.X, posInimigo.Y + 5, posInimigo.Z)
	local res = workspace:Raycast(origem, Vector3.new(0, -80, 0), rayParams)
	local chaoY = res and res.Position.Y or (posInimigo.Y - 3)

	local embaixo = Vector3.new(posInimigo.X, chaoY - CONFIG.Profundidade, posInimigo.Z)

	-- em cima do chão, 4 studs ao lado do inimigo (lado oposto ao jogador, se possível)
	local hrp = personagemHRP()
	local lado = Vector3.new(1, 0, 0)
	if hrp then
		local dif = Vector3.new(hrp.Position.X - posInimigo.X, 0, hrp.Position.Z - posInimigo.Z)
		if dif.Magnitude > 0.5 then
			lado = dif.Unit
		end
	end
	local emCima = Vector3.new(posInimigo.X + lado.X * 4, chaoY + 3.6, posInimigo.Z + lado.Z * 4)
	return chaoY, embaixo, emCima
end

local function acharNpc(nome)
	local ok, npc = pcall(function()
		return workspace:FindFirstChild(nome, true)
	end)
	if not ok or not npc then
		return nil, nil
	end
	local root = npc:FindFirstChild("HumanoidRootPart", true) or npc.PrimaryPart
	return npc, root
end

local function pontoNpc(root)
	local frente = root.CFrame.LookVector
	frente = Vector3.new(frente.X, 0, frente.Z)
	if frente.Magnitude < 0.1 then
		frente = Vector3.new(0, 0, 1)
	end
	frente = frente.Unit
	-- em cima do chão, na frente do NPC
	local base = root.Position + frente * CONFIG.DistanciaNpc
	rayParams.FilterDescendantsInstances = filtrosRaycast(nil)
	local res = workspace:Raycast(Vector3.new(base.X, base.Y + 8, base.Z), Vector3.new(0, -30, 0), rayParams)
	local y = res and (res.Position.Y + 3.6) or (root.Position.Y + 2.5)
	return Vector3.new(base.X, y, base.Z)
end

-- Inimigo (tag "Alvo") vivo com o nome de modelo pedido, o mais perto do jogador.
local function acharInimigo(modelo)
	local hrp = personagemHRP()
	local pp = hrp and hrp.Position
	local melhor, melhorD = nil, math.huge
	for _, e in ipairs(CollectionService:GetTagged("Alvo")) do
		if e:IsA("Model") and e.Name == modelo and e:GetAttribute("Alive") ~= false then
			local root = e:FindFirstChild("HumanoidRootPart") or e.PrimaryPart
			local h = e:FindFirstChild("Health")
			if root and (not h or h.Value > 0) then
				local d = pp and (root.Position - pp).Magnitude or 0
				if d < melhorD then
					melhorD = d
					melhor = { modelo = e, raiz = root, dist = d }
				end
			end
		end
	end
	return melhor, melhorD
end

local function passo()
	if not estado.ligado or not CONFIG.Ativo then
		estado.holdTarget = nil
		estado.alvo = nil
		estado.dentro = false
		estado.status = "Auto Quest desligado"
		return
	end

	-- Na trial o AutoTrial cuida do personagem; aqui pausa (e solta).
	if LocalPlayer:GetAttribute("InTrial") == true then
		estado.holdTarget = nil
		estado.alvo = nil
		estado.dentro = false
		estado.status = "pausado (na trial)"
		return
	end

	-- A trial sempre tem prioridade no TP (inclusive enquanto o AutoTrial está indo
	-- para o lobby / entrando): o AutoQuest pausa e solta o personagem.
	local tpp = genv.TrialTemPrioridade
	if type(tpp) == "function" and tpp() then
		estado.holdTarget = nil
		estado.alvo = nil
		estado.dentro = false
		estado.status = "pausado (trial tem prioridade)"
		return
	end

	-- Enquanto o AutoEgg está girando estrelas (personagem preso na estação do
	-- gacha), o AutoQuest pausa e solta o personagem.
	local ae = genv.AutoEgg
	if ae and ae.estado and ae.estado.ligado then
		estado.holdTarget = nil
		estado.alvo = nil
		estado.dentro = false
		estado.status = "pausado (abrindo estrelas - Eggs)"
		return
	end

	local mundo = LocalPlayer:GetAttribute("World")
	if type(mundo) ~= "number" then
		mundo = 1 -- padrão do jogo quando o atributo não existe
	end
	estado.mundo = mundo

	local sis = SISTEMAS[mundo]
	if estado.sistema ~= sis then
		estado.sistema = sis
		estado.holdTarget = nil
		estado.alvo = nil
		if sis then
			log("Mundo " .. sis.mundo .. " (" .. mundo .. ") — usando a quest desse mundo (" .. sis.remoto .. ")")
		else
			log("Mundo " .. tostring(mundo) .. " não tem quest — nada a fazer")
		end
	end

	if not sis then
		estado.estadoQuest = nil
		estado.titulo = nil
		estado.status = "sem quest no mundo " .. tostring(mundo)
		estado.holdTarget = nil
		return
	end
	if not sis.dados then
		estado.status = "dados da quest indisponíveis"
		return
	end

	local st = LocalPlayer:GetAttribute(sis.attrEstado) or "none"
	local stage = LocalPlayer:GetAttribute(sis.attrStage) or 0
	local p1 = LocalPlayer:GetAttribute(sis.attrProg .. "1") or 0
	local p2 = LocalPlayer:GetAttribute(sis.attrProg .. "2") or 0
	estado.estadoQuest = st
	estado.stage = stage

	local stageData = sis.dados.stages[stage]
	estado.titulo = stageData and stageData.title or nil

	local agora = os.clock()
	local remoto = ReplicatedStorage:FindFirstChild(sis.remoto)
	local function acao(nome)
		if not remoto then
			return
		end
		if estado.ultimaAcao == nome and agora - estado.ultimaAcaoEm < CONFIG.IntervaloAcao then
			return
		end
		estado.ultimaAcao = nome
		estado.ultimaAcaoEm = agora
		pcall(function()
			remoto:FireServer(nome)
		end)
		log(string.format("→ %s:FireServer(\"%s\")  [estado=%s, etapa=%s]", sis.remoto, nome, tostring(st), tostring(stage)))
	end

	-- 1) Falar com o NPC (aceitar a quest / entregar a recompensa final)
	if st == "none" or st == "return" then
		local _, root = acharNpc(sis.npc)
		local qual = (st == "none") and "accept" or "complete"
		estado.status = (st == "none" and "falando com " or "voltando para ") .. sis.npc
		estado.alvo = nil
		if root then
			local spot = pontoNpc(root)
			estado.holdTarget = spot
			estado.embaixo = false
			local hrp = personagemHRP()
			local perto = hrp and (hrp.Position - root.Position).Magnitude <= 14
			if perto then
				acao(qual)
			end
		else
			-- NPC não encontrado no workspace: tenta o remoto mesmo assim (mantém o último ponto seguro)
			acao(qual)
		end
		return
	end

	-- 2) Coletar recompensa da etapa (botão COLETAR) — continua flutuando no último ponto
	if st == "claim" then
		estado.status = "coletando recompensa (claim)"
		acao("claim")
		return
	end

	-- 3) Quest concluída: solta o personagem (a recompensa final já foi entregue no NPC)
	if st == "complete" then
		estado.status = "quest concluída ✔ (recompensa final entregue)"
		estado.holdTarget = nil
		estado.alvo = nil
		return
	end

	-- 4) Quest ativa: matar os inimigos da etapa flutuando (embaixo do chão por padrão)
	if not stageData then
		estado.status = "sem dados da etapa " .. tostring(stage)
		return
	end

	local objetivos = stageData.objectives or {}
	local pendente = nil
	local textos = {}
	for i, obj in ipairs(objetivos) do
		local pv = 0
		if i == 1 then
			pv = p1
		elseif i == 2 then
			pv = p2
		end
		local feito = pv >= obj.need
		table.insert(textos, string.format("[%d/%d] %s%s", math.min(pv, obj.need), obj.need, obj.name, feito and " ✔" or ""))
		if not pendente and not feito then
			pendente = obj
		end
	end
	estado.progressoTexto = table.concat(textos, "  ")

	if not pendente then
		-- Objetivos já batidos: o servidor muda para "claim" sozinho; por garantia tenta claim.
		estado.status = "etapa completa — aguardando COLETAR"
		acao("claim")
		return
	end

	local alvo = acharInimigo(pendente.model)
	if alvo then
		local pos = alvo.raiz.Position
		local _, embaixo, emCima = pontosDoInimigo(pos, alvo.modelo)
		estado.alvo = alvo.modelo
		estado.alvoNome = pendente.name
		estado.alvoPos = pos
		if CONFIG.FicarEmbacoDoChao then
			estado.holdTarget = embaixo
			estado.embaixo = true
		else
			estado.holdTarget = emCima
			estado.embaixo = false
		end
		estado.status = string.format("matando %s (%s) — %s", pendente.name, pendente.model, estado.progressoTexto)
	else
		-- Sem inimigo vivo (morto / esperando nascer): NÃO solta — continua flutuando
		-- no último ponto seguro para nunca cair no void.
		estado.alvo = nil
		estado.status = string.format("aguardando %s (%s) nascer — %s", pendente.name, pendente.model, estado.progressoTexto)
	end
end

local function segurarPersonagem()
	if not estado.ligado or not CONFIG.Ativo then
		return
	end
	if LocalPlayer:GetAttribute("InTrial") == true then
		return
	end
	local tpp = genv.TrialTemPrioridade
	if type(tpp) == "function" and tpp() then
		return
	end
	local alvo = estado.holdTarget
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
	if hrp.Position.Y < alvo.Y - 3 then
		hrp.CFrame = CFrame.new(alvo) -- caiu/teleportou: re-fixa
	end
	estado.dentro = true
end

local conexaoFrame = RunService.Heartbeat:Connect(function()
	local ok, erro = pcall(segurarPersonagem)
	if not ok then
		log("Erro no frame: " .. tostring(erro))
	end
end)

--[[ ===================== CÂMERA ACIMA DO CHÃO =====================
    Enquanto o personagem está embaixo do chão (embaixo do mapa a visão fica
    preta), a câmera fica logo acima da superfície olhando para o inimigo. ]]

local function superficieAcima(pos)
	rayParams.FilterDescendantsInstances = filtrosRaycast(nil)
	local res = workspace:Raycast(Vector3.new(pos.X, pos.Y + 1, pos.Z), Vector3.new(0, 80, 0), rayParams)
	return res and res.Position or (pos + Vector3.new(0, 12, 0))
end

local function atualizarCamera()
	local cam = workspace.CurrentCamera
	if not cam then
		return
	end
	local querOverride = estado.ligado and CONFIG.Ativo and CONFIG.CameraAcimaDoChao and estado.dentro and estado.embaixo and estado.holdTarget ~= nil
	if not querOverride then
		if estado.camOverride then
			estado.camOverride = false
			pcall(function()
				cam.CameraType = Enum.CameraType.Custom
			end)
		end
		return
	end

	local base
	if estado.alvoPos then
		local surf = superficieAcima(estado.alvoPos)
		base = Vector3.new(estado.alvoPos.X, math.max(surf.Y, estado.alvoPos.Y - 2), estado.alvoPos.Z)
	else
		base = superficieAcima(estado.holdTarget)
	end

	local dir = cam.CFrame.LookVector
	local plano = Vector3.new(dir.X, 0, dir.Z)
	if plano.Magnitude < 0.1 then
		plano = Vector3.new(0, 0, -1)
	end
	plano = plano.Unit
	local camPos = base - plano * 17 + Vector3.new(0, 8, 0)
	if cam.CameraType ~= Enum.CameraType.Scriptable then
		cam.CameraType = Enum.CameraType.Scriptable
	end
	cam.CFrame = CFrame.lookAt(camPos, base + Vector3.new(0, 1.5, 0))
	estado.camOverride = true
end

RunService:BindToRenderStep("PurpleAutoQuestCam", Enum.RenderPriority.Camera.Value + 1, function()
	local ok, erro = pcall(atualizarCamera)
	if not ok then
		-- evita spam: só loga erro de câmera ocasionalmente
		if not estado.erroCamEm or os.clock() - estado.erroCamEm > 5 then
			estado.erroCamEm = os.clock()
			log("Erro na câmera: " .. tostring(erro))
		end
	end
end)

local thread = task.spawn(function()
	while estado.rodando do
		local ok, erro = pcall(passo)
		if not ok then
			log("Erro no loop: " .. tostring(erro))
			task.wait(1)
		end
		task.wait(0.15)
	end
end)

local function alternar()
	estado.ligado = not estado.ligado
	if not estado.ligado then
		estado.holdTarget = nil
		estado.alvo = nil
		estado.dentro = false
		estado.status = "Auto Quest desligado"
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
		estado.holdTarget = nil
		estado.alvo = nil
		estado.dentro = false
		pcall(function()
			RunService:UnbindFromRenderStep("PurpleAutoQuestCam")
		end)
		local cam = workspace.CurrentCamera
		if cam and estado.camOverride then
			pcall(function()
				cam.CameraType = Enum.CameraType.Custom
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

genv.AutoQuest = API

log("carregado. Mundo atual=" .. tostring(LocalPlayer:GetAttribute("World")) .. " | embaixo do chão=" .. tostring(CONFIG.FicarEmbacoDoChao) .. " | câmera acima=" .. tostring(CONFIG.CameraAcimaDoChao) .. " | módulos: DB=" .. tostring(SISTEMAS[1].dados ~= nil) .. " Naruto=" .. tostring(SISTEMAS[2].dados ~= nil))

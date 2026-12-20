--[[
    AutoAtaquePets  —  auto ataque por área (pets atacando inimigos ao redor)
    ---------------------------------------------------------------------------
    Como funciona no jogo:
      * Os pets são controlados pelo servidor e só atacam o inimigo que está
        como alvo do dono (Player:GetAttribute("TargetId")) enquanto o ataque
        do dono está ativo (Player:GetAttribute("Attacking") == true).
      * Quando o alvo morre, o servidor zera o alvo e desliga o ataque — os pets
        param e o jogador precisa clicar de novo para pegar o próximo inimigo.
      * Um clique (ClickAttack) só "gruda" em um inimigo que esteja a até
        ~13-19 studs do personagem (medido no servidor). Depois que o alvo é
        marcado ele fica fixo até morrer, mesmo que o personagem se afaste.

    O que este script faz:
      * Desenha um círculo no chão ao redor do personagem (raio = CONFIG.Raio):
        verde = sem inimigo dentro; laranja = inimigo dentro do raio.
      * Se existe inimigo vivo dentro desse círculo, dispara o clique de ataque
        (ClickAttack) para marcar o alvo e religar o ataque.
      * Com o ataque ativo, os pets do jogador atacam o inimigo automaticamente.
      * Quando o inimigo morre, o script marca o próximo inimigo que estiver
        dentro do círculo, sem parar.

    Tecla X  -> liga/desliga o auto ataque (o círculo some quando desligado).
    Para ajustar ao vivo: getgenv().AutoAtaquePets.config.Raio = 25
]]

local CONFIG = {
	Raio = 46, -- distância (studs) do personagem até o inimigo para iniciar o ataque (o botão ATAQUE do jogo alcança até ~55)
	IntervaloClique = 0.15, -- segundos entre cliques do próprio script (engajamento rápido)
	TeclaToggle = Enum.KeyCode.X, -- tecla para ligar/desligar
	IgnorarShield = true, -- ignora inimigos com escudo (atributo Shield)
	IgnorarPetFull = true, -- ignora inimigos lotados de pets (atributo PetFull)
	Debug = true, -- imprime no console quando marca alvo / liga / desliga

	-- Ação Boss (botão "ATAQUE" que aparece em cima de bosses como o KeichoNijimura):
	-- nesses inimigos o clique comum não marca o alvo; é preciso mandar o BossAttack.
	UsarAcaoBoss = true, -- se o clique normal não engajar, aciona o ATAQUE sozinho
	EsperaAposClique = 0.15, -- s: após um clique sem engajar, quanto esperar antes do ATAQUE
	EsperaSemClique = 0.45, -- s: se nenhum clique saiu (auto click desligado), quanto esperar
	IntervaloAcaoBoss = 1.0, -- intervalo mínimo entre acionamentos do ATAQUE (evita mandar 2 "start" seguidos)

	-- Círculo visível no chão mostrando a área de ataque
	MostrarCirculo = true,
	CorCirculo = Color3.fromRGB(60, 255, 130), -- sem inimigo dentro do raio
	CorCirculoAtivo = Color3.fromRGB(255, 170, 40), -- inimigo dentro do raio
	TransparenciaBorda = 0.05, -- 0 = sólido, 1 = invisível
	TransparenciaArea = 0.9, -- preenchimento suave do círculo
	DestacarAlvo = true, -- contorna o inimigo que está sendo atacado pelos pets
	CorDestaque = Color3.fromRGB(255, 120, 20),
}

local Services = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local LocalPlayer = Players.LocalPlayer
local ClickAttack = ReplicatedStorage:WaitForChild("ClickAttack")
local BossAttack = ReplicatedStorage:WaitForChild("BossAttack")

local genv = (typeof(getgenv) == "function" and getgenv()) or _G
if genv.AutoAtaquePets and type(genv.AutoAtaquePets.destroy) == "function" then
	pcall(genv.AutoAtaquePets.destroy) -- encerra uma execução anterior, se existir
end

local estado = {
	ligado = true,
	rodando = true,
	alvoAtual = nil, -- { modelo, id, nome }
	inimigoNoRaio = false,
	tentandoDesde = nil, -- desde quando está tentando engajar com clique normal
	ultimoAcaoBoss = 0, -- último BossAttack "start" enviado
	contadorSeed = 0, -- mesmo contador do botão ATAQUE (AtkSeed + contador)
}

local function log(mensagem)
	if CONFIG.Debug then
		print("[AutoAtaquePets] " .. mensagem)
	end
end

--[[ ======================= CÍRCULO VISÍVEL ======================= ]]

local circulo = nil
local partesCirculo = {} -- partes que mudam de cor
local raioCirculo = 0
local corCirculoAtual = nil
local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude

local function destruirCirculo()
	if circulo then
		circulo:Destroy()
		circulo = nil
	end
	partesCirculo = {}
	raioCirculo = 0
	corCirculoAtual = nil
end

local function criarCirculo()
	destruirCirculo()
	if not CONFIG.MostrarCirculo then
		return
	end

	local raio = CONFIG.Raio
	local corInicial = if estado.inimigoNoRaio then CONFIG.CorCirculoAtivo else CONFIG.CorCirculo
	local modelo = Instance.new("Model")
	modelo.Name = "AutoAtaquePets_Circulo"

	-- Borda: anel de segmentos (Neon) em volta do personagem
	local segmentos = 64
	local espessura = 0.55
	local altura = 0.12
	local comprimento = (2 * math.pi * raio / segmentos) * 1.35
	for i = 1, segmentos do
		local ang = (i - 1) / segmentos * 2 * math.pi
		local pos = Vector3.new(math.cos(ang) * raio, 0, math.sin(ang) * raio)
		local tangente = Vector3.new(-math.sin(ang), 0, math.cos(ang))
		local parte = Instance.new("Part")
		parte.Name = "Borda"
		parte.Anchored = true
		parte.CanCollide = false
		parte.CanQuery = false
		parte.CanTouch = false
		parte.CastShadow = false
		parte.Material = Enum.Material.Neon
		parte.Color = corInicial
		parte.Transparency = CONFIG.TransparenciaBorda
		parte.Size = Vector3.new(espessura, altura, comprimento)
		parte.CFrame = CFrame.new(pos, pos + tangente)
		parte.Parent = modelo
		table.insert(partesCirculo, parte)
	end

	-- Preenchimento suave da área (disco fino deitado no chão)
	local disco = Instance.new("Part")
	disco.Name = "Area"
	disco.Anchored = true
	disco.CanCollide = false
	disco.CanQuery = false
	disco.CanTouch = false
	disco.CastShadow = false
	disco.Shape = Enum.PartType.Cylinder
	disco.Material = Enum.Material.Neon
	disco.Color = corInicial
	disco.Transparency = CONFIG.TransparenciaArea
	disco.Size = Vector3.new(0.04, raio * 2, raio * 2)
	disco.CFrame = CFrame.Angles(0, 0, math.rad(90))
	disco.Parent = modelo
	table.insert(partesCirculo, disco)

	modelo.WorldPivot = CFrame.new()

	-- Posiciona no personagem ANTES de entrar no workspace: o WorldCullClient do jogo
	-- classifica cada Model pelo pivô na hora em que ele entra no workspace e depois
	-- esconde (LocalTransparencyModifier = 1) tudo que ele acha que é de outro mundo.
	local raiz = LocalPlayer.Character and LocalPlayer.Character:FindFirstChild("HumanoidRootPart")
	local base = if raiz then raiz.Position else Vector3.new(0, -500, 0)
	modelo:PivotTo(CFrame.new(base.X, base.Y - 2.85, base.Z))

	modelo.Parent = workspace
	circulo = modelo
	raioCirculo = raio
	corCirculoAtual = corInicial
end

local function atualizarCorCirculo(ativo)
	if not circulo then
		return
	end
	local cor = ativo and CONFIG.CorCirculoAtivo or CONFIG.CorCirculo
	if cor ~= corCirculoAtual then
		corCirculoAtual = cor
		for _, parte in ipairs(partesCirculo) do
			parte.Color = cor
		end
	end
end

-- Segue o personagem todo frame, colado no chão (ou logo abaixo dos pés, voando).
local function posicionarCirculo()
	if not estado.ligado then
		return
	end
	if not CONFIG.MostrarCirculo then
		if circulo then
			destruirCirculo() -- desligou o círculo pelo GUI: some na hora
		end
		return
	end
	if not circulo or raioCirculo ~= CONFIG.Raio or circulo.Parent ~= workspace then
		criarCirculo() -- primeiro frame, raio alterado ao vivo ou círculo removido do workspace
		atualizarCorCirculo(estado.inimigoNoRaio)
	end
	if not circulo then
		return
	end

	-- O WorldCullClient do jogo esconde com LocalTransparencyModifier as coisas que ele
	-- acha que são de outro mundo/isla. Desfaz isso no nosso círculo para ele ficar
	-- visível em TODAS as ilhas, mesmo depois de trocar de mundo.
	for _, parte in ipairs(partesCirculo) do
		if parte.LocalTransparencyModifier ~= 0 then
			parte.LocalTransparencyModifier = 0
		end
	end

	local personagem = LocalPlayer.Character
	local raiz = personagem and personagem:FindFirstChild("HumanoidRootPart")
	if not raiz then
		return
	end

	local base = raiz.Position
	rayParams.FilterDescendantsInstances = { personagem, circulo, workspace:FindFirstChild("PetsWorld") }
	local resultado = workspace:Raycast(base, Vector3.new(0, -14, 0), rayParams)
	local y = if resultado then resultado.Position.Y + 0.08 else base.Y - 2.85
	circulo:PivotTo(CFrame.new(base.X, y, base.Z))
end

--[[ ======================= DESTAQUE DO ALVO ======================= ]]

local destaque = nil
local destaqueModelo = nil

local function limparDestaque()
	if destaque then
		destaque:Destroy()
		destaque = nil
	end
	destaqueModelo = nil
end

-- Contorna o inimigo que os pets estão atacando (mostra onde os golpes estão caindo).
local function atualizarDestaque(modeloAlvo)
	if not CONFIG.DestacarAlvo then
		limparDestaque()
		return
	end
	if modeloAlvo and modeloAlvo.Parent then
		if destaque == nil or destaque.Parent == nil or destaqueModelo ~= modeloAlvo then
			limparDestaque()
			local h = Instance.new("Highlight")
			h.Name = "AutoAtaquePets_Alvo"
			h.Adornee = modeloAlvo
			h.FillColor = CONFIG.CorDestaque
			h.FillTransparency = 0.7
			h.OutlineColor = Color3.fromRGB(255, 255, 255)
			h.OutlineTransparency = 0.05
			h.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
			h.Parent = workspace
			destaque = h
			destaqueModelo = modeloAlvo
		end
	else
		limparDestaque()
	end
end

--[[ ======================= LÓGICA DO AUTO ATAQUE ======================= ]]

-- Retorna o inimigo mais próximo dentro do raio e o modelo do alvo atual (se vivo).
local function analisar(posicaoPersonagem, idAlvoAtual)
	local maisProximo, menorDist = nil, math.huge
	local modeloAlvo = nil

	for _, inimigo in ipairs(Services:GetTagged("Alvo")) do
		if inimigo:IsA("Model") and inimigo:GetAttribute("Alive") ~= false then
			local id = inimigo:GetAttribute("TargetId")

			-- O alvo atual continua válido enquanto estiver vivo, mesmo que já tenha
			-- ficado "cheio" de pets (PetFull) ou saído do raio.
			if idAlvoAtual and idAlvoAtual ~= 0 and id == idAlvoAtual then
				modeloAlvo = modeloAlvo or inimigo
			end

			local bloqueado = (CONFIG.IgnorarShield and inimigo:GetAttribute("Shield") == true)
				or (CONFIG.IgnorarPetFull and inimigo:GetAttribute("PetFull") == true)

			local raiz = inimigo:FindFirstChild("HumanoidRootPart") or inimigo.PrimaryPart
			if raiz and not bloqueado and posicaoPersonagem then
				local dist = (raiz.Position - posicaoPersonagem).Magnitude
				if dist <= CONFIG.Raio and dist < menorDist then
					menorDist = dist
					maisProximo = {
						modelo = inimigo,
						id = id,
						nome = inimigo.Name,
						dist = dist,
					}
				end
			end
		end
	end

	return maisProximo, modeloAlvo
end

local function clicar()
	local agora = os.clock()
	LocalPlayer:SetAttribute("ClickSentAt", agora)
	LocalPlayer:SetAttribute("ClickSfx", (LocalPlayer:GetAttribute("ClickSfx") or 0) + 1)
	ClickAttack:FireServer()
end

-- Mesmo envio do botão "ATAQUE" (BossClient): BossAttack("start", modelo, seed).
-- O seed é AtkSeed + contador (igual ao contador u59 do botão); sem AtkSeed, vai 0.
local function dispararAcaoBoss(inimigo)
	-- Confere de novo na hora do envio: se o ataque já engatou (clique ou um ATAQUE
	-- anterior), não manda outro "start" por cima.
	if LocalPlayer:GetAttribute("Attacking") == true then
		return
	end
	local base = LocalPlayer:GetAttribute("AtkSeed")
	local seed
	if type(base) == "number" then
		estado.contadorSeed += 1
		seed = base + estado.contadorSeed
	else
		seed = 0
	end
	estado.ultimoAcaoBoss = os.clock()
	local ok = pcall(function()
		BossAttack:FireServer("start", inimigo.modelo, seed)
	end)
	if ok and not estado.avisouAcaoBoss then
		estado.avisouAcaoBoss = true
		log(string.format("Botão ATAQUE acionado em %s (#%s, %.1f studs) — clique comum não engajou, usando BossAttack.", inimigo.nome, tostring(inimigo.id), inimigo.dist))
	end
end

local function passo()
	if not estado.ligado then
		return
	end

	local personagem = LocalPlayer.Character
	local raiz = personagem and personagem:FindFirstChild("HumanoidRootPart")
	local humanoid = personagem and personagem:FindFirstChildOfClass("Humanoid")
	if not raiz or (humanoid and humanoid.Health <= 0) then
		return
	end

	local atacando = LocalPlayer:GetAttribute("Attacking") == true
	local idAlvo = LocalPlayer:GetAttribute("TargetId")
	if type(idAlvo) ~= "number" then
		idAlvo = 0
	end

	local inimigoNoRaio, modeloAlvo = analisar(raiz.Position, idAlvo)
	local alvoVivo = atacando and idAlvo ~= 0 and modeloAlvo ~= nil

	-- Contorna o inimigo que os pets estão atacando agora.
	atualizarDestaque(if alvoVivo then modeloAlvo else nil)

	-- Cor do círculo: laranja quando tem inimigo dentro do raio.
	if estado.inimigoNoRaio ~= (inimigoNoRaio ~= nil) then
		estado.inimigoNoRaio = inimigoNoRaio ~= nil
		atualizarCorCirculo(estado.inimigoNoRaio)
	end

	-- Nada por perto e sem alvo ativo: zera as tentativas e aguarda.
	if not inimigoNoRaio and not alvoVivo then
		estado.tentandoDesde = nil
		estado.avisouAcaoBoss = false
		if estado.alvoAtual then
			estado.alvoAtual = nil
			log("Nenhum inimigo no raio (" .. CONFIG.Raio .. " studs). Aguardando...")
		end
		return
	end

	-- Ação Boss (botão "ATAQUE" que aparece em cima do inimigo): alguns bosses não
	-- aceitam o clique comum. Se o clique normal não engajou em TempoAteAcaoBoss,
	-- manda o mesmo BossAttack "start" que o botão ATAQUE manda.
	if alvoVivo then
		estado.tentandoDesde = nil
		estado.avisouAcaoBoss = false
	elseif inimigoNoRaio then
		local agora = os.clock()
		estado.tentandoDesde = estado.tentandoDesde or agora
		-- Já saiu algum clique (do auto click rápido ou do próprio script) desde que o
		-- inimigo entrou no raio? Se sim, o BossAttack pode entrar bem mais cedo.
		local cliqueSaiu = (LocalPlayer:GetAttribute("ClickSentAt") or 0) >= estado.tentandoDesde
		local espera = if cliqueSaiu then CONFIG.EsperaAposClique else CONFIG.EsperaSemClique
		if CONFIG.UsarAcaoBoss
			and not atacando
			and agora - estado.tentandoDesde >= espera
			and agora - estado.ultimoAcaoBoss >= CONFIG.IntervaloAcaoBoss then
			dispararAcaoBoss(inimigoNoRaio)
		end
	end

	-- Mantém o ritmo de cliques compartilhando o mesmo relógio do auto click do jogo.
	if os.clock() - (LocalPlayer:GetAttribute("ClickSentAt") or 0) < CONFIG.IntervaloClique then
		return
	end

	pcall(clicar)

	-- Avisa no console quando um novo ciclo de ataque começa (havia inimigo no raio
	-- mas o ataque estava parado). Durante o ciclo o alvo é atualizado em silêncio.
	if inimigoNoRaio then
		local novoCiclo = estado.alvoAtual == nil
		estado.alvoAtual = {
			modelo = inimigoNoRaio.modelo,
			id = inimigoNoRaio.id,
			nome = inimigoNoRaio.nome,
		}
		if novoCiclo then
			log(string.format("Inimigo no raio: %s (#%s) a %.1f studs — ataque disparado, pets atacando.", inimigoNoRaio.nome, tostring(inimigoNoRaio.id), inimigoNoRaio.dist))
		end
	elseif estado.alvoAtual then
		estado.alvoAtual = nil -- alvo fixo fora do raio: pets continuam até ele morrer
	end
end

local function alternar()
	estado.ligado = not estado.ligado
	if not estado.ligado then
		estado.alvoAtual = nil
		estado.inimigoNoRaio = false
		estado.tentandoDesde = nil
		estado.avisouAcaoBoss = false
		limparDestaque()
	end
	log(estado.ligado and ("LIGADO — raio de " .. CONFIG.Raio .. " studs (tecla " .. CONFIG.TeclaToggle.Name .. " desliga)") or "DESLIGADO")
end

local conexaoTecla = UserInputService.InputBegan:Connect(function(entrada, processadoPeloJogo)
	if processadoPeloJogo then
		return
	end
	if entrada.KeyCode == CONFIG.TeclaToggle then
		alternar()
	end
end)

local conexaoRender = RunService.RenderStepped:Connect(function()
	local ok, erro = pcall(posicionarCirculo)
	if not ok then
		log("Erro no círculo: " .. tostring(erro))
	end
end)

local thread = task.spawn(function()
	while estado.rodando do
		local ok, erro = pcall(passo)
		if not ok then
			log("Erro no loop: " .. tostring(erro))
			task.wait(1)
		end
		task.wait(0.01)
	end
end)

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
		if conexaoTecla then
			conexaoTecla:Disconnect()
			conexaoTecla = nil
		end
		if conexaoRender then
			conexaoRender:Disconnect()
			conexaoRender = nil
		end
		destruirCirculo()
		limparDestaque()
		if thread then
			task.cancel(thread)
			thread = nil
		end
	end,
}

genv.AutoAtaquePets = API

log("carregado. Tecla " .. CONFIG.TeclaToggle.Name .. " liga/desliga. Raio: " .. CONFIG.Raio .. " studs | clique a cada " .. CONFIG.IntervaloClique .. "s | círculo visível: " .. tostring(CONFIG.MostrarCirculo))

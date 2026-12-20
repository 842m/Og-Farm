--[[
    AutoClick  —  aperta o botão de clique (ClickGui.Clique) no ritmo máximo que o jogo aceita.
    ---------------------------------------------------------------------------
    Como o botão funciona no jogo (ClickButtonClient / AutoClickClient):
      * O botão "Clique" tem uma trava interna de 0.11s entre cliques: mais rápido que isso
        o próprio botão ignora o clique.
      * Cada clique do botão faz: ClickSentAt = os.clock(); ClickSfx += 1;
        ClickAttack:FireServer(); e dá um "pulso" no botão (UIScale 0.88 -> 1 em 0.1s).
      * O auto click nativo do jogo também dispara ClickAttack, a cada 0.4s, mas só
        enquanto Attacking == true (ou seja, com um alvo já marcado pelo botão ATAQUE).
      * Testes no cliente: disparar ClickAttack em rajada (10ms) não marca alvo nenhum e
        fica sendo ignorado pelo servidor; o clique válido é o que respeita o ritmo do
        botão (~0.11s). Quem marca o alvo é o botão ATAQUE (BossAttack "start"), que o
        AutoAtaquePets já aciona sozinho.

    O que este script faz:
      * Enquanto o botão de clique está ativo (ClickGui.Enabled e Clique.Visible) e há
        ataque em andamento (Attacking == true), aperta o botão a cada CONFIG.Intervalo
        segundos (padrão 0.11s = ~9 cliques/s, o limite do botão), com o mesmo pulso
        visual e som do clique real (ClickSentAt / ClickSfx / UIScale do botão).
      * Quando o botão some (menu aberto / gacha / UI escondida) ou o ataque para, pausa
        sozinho e volta quando dá para clicar de novo.

    Tecla C  -> liga/desliga o auto click.
    Para ajustar ao vivo: getgenv().AutoClickRapido.config.Intervalo = 0.11
]]

local CONFIG = {
	Intervalo = 0.11, -- segundos entre cliques (0.11 = trava do próprio botão; ~9 cliques/s)
	TeclaToggle = Enum.KeyCode.C, -- tecla para ligar/desligar
	SoComBotaoAtivo = true, -- só clica quando o botão de click está visível/habilitado
	SoQuandoAtacando = true, -- só clica com ataque em andamento (Attacking == true), igual ao auto click do jogo
	PulsarBotao = true, -- faz o pulso visual do botão (UIScale 0.88 -> 1) igual ao clique real
	Debug = true, -- imprime no console ao ligar/desligar
}

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local LocalPlayer = Players.LocalPlayer
local ClickAttack = ReplicatedStorage:WaitForChild("ClickAttack")

local genv = (typeof(getgenv) == "function" and getgenv()) or _G
if genv.AutoClick100 and type(genv.AutoClick100.destroy) == "function" then
	pcall(genv.AutoClick100.destroy) -- encerra o script antigo de 100 ms, se ainda existir
end
if genv.AutoClickRapido and type(genv.AutoClickRapido.destroy) == "function" then
	pcall(genv.AutoClickRapido.destroy) -- encerra uma execução anterior deste script
end

local estado = {
	ligado = true,
	rodando = true,
	cliques = 0, -- total de cliques enviados
	ultimoClique = 0,
	pulsando = false,
}

local function log(mensagem)
	if CONFIG.Debug then
		print("[AutoClickRapido] " .. mensagem)
	end
end

-- O botão de clique está disponível para apertar?
local function botaoClique()
	local gui = LocalPlayer:FindFirstChild("PlayerGui")
	local clickGui = gui and gui:FindFirstChild("ClickGui")
	if not clickGui then
		return nil, nil
	end
	local botao = clickGui:FindFirstChild("Clique")
	if not botao or not botao.Visible then
		return nil, nil
	end
	if CONFIG.SoComBotaoAtivo and not clickGui.Enabled then
		return nil, nil
	end
	return botao, clickGui
end

-- Pulso visual do botão, igual ao clique real / auto click nativo (UIScale 0.88 -> 1).
local function pulsarBotao(botao)
	if not CONFIG.PulsarBotao or not botao then
		return
	end
	local escala = botao:FindFirstChildOfClass("UIScale")
	if not escala then
		return
	end
	escala.Scale = 0.88
	TweenService:Create(escala, TweenInfo.new(0.1), { Scale = 1 }):Play()
end

-- Mesmo clique do ClickButtonClient: relógio, som, pulso do botão e disparo do ataque.
local function clicar(botao)
	local agora = os.clock()
	LocalPlayer:SetAttribute("ClickSentAt", agora)
	LocalPlayer:SetAttribute("ClickSfx", (LocalPlayer:GetAttribute("ClickSfx") or 0) + 1)
	pulsarBotao(botao)
	ClickAttack:FireServer()
	estado.ultimoClique = agora
	estado.cliques += 1
end

local function passo()
	if not estado.ligado then
		return
	end
	if CONFIG.SoQuandoAtacando and LocalPlayer:GetAttribute("Attacking") ~= true then
		return
	end
	local botao
	if CONFIG.SoComBotaoAtivo then
		botao = botaoClique()
		if not botao then
			return
		end
	end

	local agora = os.clock()
	-- respeita a trava do botão (nunca mais rápido que 0.11s, senão o servidor ignora)
	local minimo = 0.11
	local intervalo = math.max(CONFIG.Intervalo, minimo)
	if agora - estado.ultimoClique < intervalo then
		return
	end
	if agora - (LocalPlayer:GetAttribute("ClickSentAt") or 0) < intervalo then
		return
	end

	pcall(clicar, botao)
end

local function alternar()
	estado.ligado = not estado.ligado
	log(estado.ligado and ("LIGADO — clicando no botão a cada " .. math.floor(math.max(CONFIG.Intervalo, 0.11) * 1000 + 0.5) .. " ms (tecla " .. CONFIG.TeclaToggle.Name .. " desliga)")
		or ("DESLIGADO — " .. estado.cliques .. " cliques enviados"))
end

local conexaoTecla = UserInputService.InputBegan:Connect(function(entrada, processadoPeloJogo)
	if processadoPeloJogo then
		return
	end
	if entrada.KeyCode == CONFIG.TeclaToggle then
		alternar()
	end
end)

local thread = task.spawn(function()
	while estado.rodando do
		local ok, erro = pcall(passo)
		if not ok then
			log("Erro no loop: " .. tostring(erro))
			task.wait(1)
		end
		task.wait() -- 1 iteração por frame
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
		if thread then
			task.cancel(thread)
			thread = nil
		end
	end,
}

genv.AutoClickRapido = API

log("carregado. Tecla " .. CONFIG.TeclaToggle.Name .. " liga/desliga. Intervalo: " .. math.floor(math.max(CONFIG.Intervalo, 0.11) * 1000 + 0.5) .. " ms (trava do botão) | só com ataque ativo: " .. tostring(CONFIG.SoQuandoAtacando))

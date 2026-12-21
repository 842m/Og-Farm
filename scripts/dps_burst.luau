--[[
    DpsBurst  —  burst de ClickAttack sincronizado com o ultimate dos pets.
    ---------------------------------------------------------------------------
    O que foi descoberto nos testes:
      * O ultimate dos pets (quando o Charge chega em 5/5) soma ~50–76k de dano
        de uma vez, mas normalmente o servidor divide esse dano na janela de DPS.
      * Se uma rajada grande de ClickAttack:FireServer() chegar ao servidor pouco
        antes do ultimate, o servidor contabiliza o burst quase 1:1 no atributo
        DPS e grava o pico em Stat_MaxDPS (ex.: 52.766 -> 76.619).
      * Isso NÃO duplica o dano real dos pets; é uma falha na medição/estatística
        de DPS do servidor (RemoteEvent spam). O efeito passa sozinho.

    Como este script automatiza:
      * Observa o atributo Charge dos pets do jogador em Workspace.PetsWorld.
      * Quando algum pet chega em Charge >= CONFIG.CargaMinima (4/5), ou seja,
        ~1–2s antes do ultimate, envia CONFIG.Quantidade ClickAttack:FireServer().
      * Respeita um cooldown entre rajadas para não spammar sem parar.

    Ligado/desligado pela opção "Burst de DPS" na aba Farm.
]]

local CONFIG = {
	Ativo = false, -- ligado/desligado pela opção na aba Farm
	Quantidade = 2000, -- ClickAttack:FireServer() por rajada
	CargaMinima = 4, -- dispara quando algum pet está com Charge >= 4 (de 5)
	Cooldown = 8, -- segundos mínimos entre rajadas
	Debug = true, -- logs no console
}

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local LocalPlayer = Players.LocalPlayer
local ClickAttack = ReplicatedStorage:FindFirstChild("ClickAttack") or ReplicatedStorage:WaitForChild("ClickAttack", 10)

local genv = (typeof(getgenv) == "function" and getgenv()) or _G
if genv.DpsBurst and type(genv.DpsBurst.destroy) == "function" then
	pcall(genv.DpsBurst.destroy) -- encerra uma execução anterior, se existir
end

local estado = {
	ligado = false,
	rodando = true,
	disparos = 0,
	ultimoDisparo = 0,
	ultimoTexto = "aguardando...",
	ultimoErro = nil,
}

local function log(mensagem)
	if CONFIG.Debug then
		print("[DpsBurst] " .. mensagem)
	end
end

-- Pets do jogador (Workspace.PetsWorld tem os modelos replicados dos pets equipados).
local function petsDoJogador()
	local petsWorld = workspace:FindFirstChild("PetsWorld")
	if not petsWorld then
		return {}
	end
	local lista = {}
	local meuId = LocalPlayer.UserId
	for _, pet in ipairs(petsWorld:GetChildren()) do
		if pet:IsA("Model") then
			local owner = pet:GetAttribute("OwnerId")
			if tonumber(owner) == meuId then
				table.insert(lista, pet)
			end
		end
	end
	return lista
end

local function enviarRajada()
	if not ClickAttack then
		return false, "ClickAttack não encontrado"
	end
	local quantidade = math.clamp(math.floor(tonumber(CONFIG.Quantidade) or 2000), 1, 10000)
	local ok, err = pcall(function()
		for _ = 1, quantidade do
			ClickAttack:FireServer()
		end
	end)
	if ok then
		return true, nil
	end
	return false, tostring(err)
end

local function dispararBurst(motivo)
	local ok, err = enviarRajada()
	if ok then
		estado.disparos += 1
		estado.ultimoDisparo = os.clock()
		estado.ultimoErro = nil
		estado.ultimoTexto = string.format("burst #%d enviado (%s)", estado.disparos, tostring(motivo or "carga"))
		log(string.format(
			"%s — %d ClickAttack enviados (disparo #%d)",
			estado.ultimoTexto, math.floor(tonumber(CONFIG.Quantidade) or 2000), estado.disparos
		))
		return true
	end
	estado.ultimoErro = err
	estado.ultimoTexto = "falhou: " .. tostring(err)
	log("falha ao enviar rajada: " .. tostring(err))
	return false
end

local function passo()
	if not estado.ligado then
		return
	end
	if not ClickAttack then
		return
	end
	if LocalPlayer:GetAttribute("Attacking") ~= true then
		return
	end
	local agora = os.clock()
	if agora - estado.ultimoDisparo < (tonumber(CONFIG.Cooldown) or 8) then
		return
	end
	local pets = petsDoJogador()
	if #pets == 0 then
		return
	end
	local cargaMinima = math.clamp(math.floor(tonumber(CONFIG.CargaMinima) or 4), 1, 5)
	local maiorCarga = 0
	local pronto = false
	for _, pet in ipairs(pets) do
		local carga = tonumber(pet:GetAttribute("Charge")) or 0
		if carga > maiorCarga then
			maiorCarga = carga
		end
		if carga >= cargaMinima then
			pronto = true
		end
	end
	if not pronto then
		return
	end
	dispararBurst(string.format("carga %d/5", maiorCarga))
end

local thread = task.spawn(function()
	while estado.rodando do
		local ok, err = pcall(passo)
		if not ok then
			estado.ultimoErro = tostring(err)
			log("Erro no loop: " .. tostring(err))
			task.wait(1)
		end
		task.wait(0.05)
	end
end)

local function alternar()
	estado.ligado = not estado.ligado
	CONFIG.Ativo = estado.ligado
	estado.ultimoTexto = estado.ligado and "ligado — aguardando carga 4/5 dos pets" or "desligado"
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
	forcarBurst = function()
		return dispararBurst("manual")
	end,
	petsDoJogador = petsDoJogador,
	destroy = function()
		estado.rodando = false
		if thread then
			task.cancel(thread)
			thread = nil
		end
	end,
}

genv.DpsBurst = API

log("carregado. Ativo=" .. tostring(CONFIG.Ativo) .. " | quantidade=" .. tostring(CONFIG.Quantidade) .. " | cargaMinima=" .. tostring(CONFIG.CargaMinima) .. "/5 | cooldown=" .. tostring(CONFIG.Cooldown) .. "s")

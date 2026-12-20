--[[
    WebhookNotify  —  notificações via webhook do Discord (URL configurada na aba Configs).
    ---------------------------------------------------------------------------
    Avisa quando:
      * PET MÍTICO OU SECRET: algum pet novo (qualquer giro, automático ou manual)
        que apareça no atributo "PetsJson" com raridade >= 5 (Mítico, Instinto,
        Special, Christmas) ou com secret = true.
          Raridades do jogo (GachaData.Rarities):
            1 Comum | 2 Raro | 3 Épico | 4 Lendário | 5 Mítico | 6 Instinto
            7 Special | 8 Christmas   (+ flag secret = true)
      * TRIAL: resultado da trial (evento TrialState com {result=...}):
        vitória/derrota, sala (wave) alcançada, tempo, dano, abates,
        Yen farmado e gotas (rows do resultado).
      * LEVEL UP do personagem: quando o atributo "Level" do LocalPlayer aumenta.

    A configuração fica em genv.PurpleFarmWebhookCfg (compartilhada com a GUI):
      { url = "https://discord.com/api/webhooks/...", ativo = true,
        pets = true, trial = true, level = true }

    HTTP: usa request() ou http_request() do executor (POST JSON).
]]

local CONFIG = {
	Debug = true,
	IntervaloFila = 0.6, -- pausa entre envios (rate limit do Discord: ~5 por 2s)
	MaxFila = 40,
	-- Imagem do banner que aparece em todos os embeds do webhook (enviada pelo usuário)
	ImagemBanner = "https://files.catbox.moe/us0q6z.jpg",
}

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local HttpService = game:GetService("HttpService")

local LocalPlayer = Players.LocalPlayer

local genv = (typeof(getgenv) == "function" and getgenv()) or _G
if genv.WebhookNotify and type(genv.WebhookNotify.destroy) == "function" then
	pcall(genv.WebhookNotify.destroy)
end

-- Configuração compartilhada com a GUI (salva entre reloads do script)
local config = genv.PurpleFarmWebhookCfg
if type(config) ~= "table" then
	config = {}
end
genv.PurpleFarmWebhookCfg = config
if config.url == nil then config.url = "" end
if config.ativo == nil then config.ativo = true end
if config.pets == nil then config.pets = true end
if config.trial == nil then config.trial = true end
if config.level == nil then config.level = true end

local estado = {
	enviadas = 0,
	falhas = 0,
	ultimoEnvio = "",
	ultimoErro = "",
	status = "Webhook não configurado (aba Configs)",
	fila = 0,
	emTrial = false,
	salaMax = 0,
}

local function log(msg)
	if CONFIG.Debug then
		print("[Webhook] " .. msg)
	end
end

-- GachaData (raridades e byId) e módulos auxiliares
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

local NOMES_BANNER = {
	dragon = "Dragon Ball",
	naruto = "Naruto",
	jojo = "JoJo",
	natal = "Natal",
	special = "Special",
}
local NOMES_MUNDO = {
	[1] = "Dragon Ball",
	[2] = "Naruto",
	[3] = "JoJo",
	[4] = "Trial / Céu",
	[5] = "One Piece",
	[6] = "Natal",
}

-- Formata número com separador de milhar (pt-BR)
local function fmtNum(n)
	n = tonumber(n) or 0
	local inteiro = math.floor(math.abs(n))
	local s = tostring(inteiro)
	local resultado = s:reverse():gsub("(%d%d%d)", "%1."):reverse():gsub("^%.", "")
	return (n < 0 and "-" or "") .. resultado
end

local function fmtTempo(seg)
	seg = math.max(0, math.floor(tonumber(seg) or 0))
	local h = seg // 3600
	local m = (seg % 3600) // 60
	local s = seg % 60
	if h > 0 then
		return string.format("%d:%02d:%02d", h, m, s)
	end
	return string.format("%02d:%02d", m, s)
end

local function trim(v)
	return (tostring(v or ""):gsub("^%s+", ""):gsub("%s+$", ""))
end

local function urlValida(url)
	url = trim(url)
	if url == "" or url:find("%s") then
		return false
	end
	return url:match("^https?://[^/]+") ~= nil
end

local function corDeRaridade(rank)
	local r = GachaData and GachaData.Rarities and GachaData.Rarities[rank]
	local c = r and r.color
	if typeof(c) == "Color3" then
		return math.floor(c.R * 255) * 65536 + math.floor(c.G * 255) * 256 + math.floor(c.B * 255)
	end
	return 0x8A2BE2
end

--[[ ---------- Banner (imagem enviada pelo usuário) ---------- ]]
-- O arquivo de imagem fica no workspace do executor em base64 (ogfarm_banner.b64).
-- Decodificamos uma vez e mandamos como ANEXO em cada mensagem do webhook
-- (multipart/form-data, embed.image.url = "attachment://ogfarm_banner.jpg").
-- Assim a imagem é hospedada pelo próprio Discord e sempre aparece no embed,
-- sem depender de site externo.

local NOME_ARQUIVO_BANNER = "ogfarm_banner.jpg"
local ARQUIVO_BANNER_B64 = "ogfarm_banner.b64"
local bannerBytes = nil

local function b64decode(s)
	local alfabeto = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
	local mapa = {}
	for i = 1, 64 do
		mapa[alfabeto:sub(i, i)] = i - 1
	end
	local partes = {}
	local n = #s
	local i = 1
	while i <= n do
		local c1 = s:sub(i, i)
		if c1 == "=" or c1 == "\n" or c1 == "\r" then
			break
		end
		local v1 = mapa[c1]
		local v2 = mapa[s:sub(i + 1, i + 1)]
		local v3 = mapa[s:sub(i + 2, i + 2)]
		local v4 = mapa[s:sub(i + 3, i + 3)]
		if not v1 or not v2 then
			break
		end
		local b1 = v1 * 4 + math.floor(v2 / 16)
		local b2 = v3 and ((v2 % 16) * 16 + math.floor(v3 / 4)) or nil
		local b3 = (v3 and v4) and ((v3 % 4) * 64 + v4) or nil
		partes[#partes + 1] = string.char(b1)
		if b2 then
			partes[#partes + 1] = string.char(b2)
		end
		if b3 then
			partes[#partes + 1] = string.char(b3)
		end
		i += 4
	end
	return table.concat(partes)
end

local function carregarBanner()
	if type(readfile) ~= "function" then
		return false
	end
	local ok, dados = pcall(readfile, ARQUIVO_BANNER_B64)
	if ok and type(dados) == "string" and #dados > 100 then
		local ok2, bytes = pcall(b64decode, dados)
		if ok2 and type(bytes) == "string" and #bytes > 1000 and bytes:sub(1, 2) == "\255\216" then
			bannerBytes = bytes
			return true
		end
	end
	return false
end

local temBannerLocal = carregarBanner()

--[[ ---------- HTTP / fila de envio ---------- ]]

local fila = {}
local workerRodando = false

-- Monta o corpo multipart/form-data com o payload_json + o arquivo do banner
local function montarMultipart(payload)
	local boundary = "----OGFARMBOUNDARY" .. tostring(math.random(100000000, 999999999)) .. tostring(math.random(100000000, 999999999))
	local json = HttpService:JSONEncode(payload)
	local body = table.concat({
		"--" .. boundary .. "\r\n",
		'Content-Disposition: form-data; name="payload_json"\r\n',
		"Content-Type: application/json\r\n\r\n",
		json,
		"\r\n--" .. boundary .. "\r\n",
		'Content-Disposition: form-data; name="files[0]"; filename="' .. NOME_ARQUIVO_BANNER .. '"\r\n',
		"Content-Type: image/jpeg\r\n\r\n",
		bannerBytes,
		"\r\n--" .. boundary .. "--\r\n",
	})
	return body, "multipart/form-data; boundary=" .. boundary
end

local function postar(url, payload)
	local headers, body
	if bannerBytes then
		body, headers = montarMultipart(payload)
		headers = { ["Content-Type"] = headers }
	else
		body = HttpService:JSONEncode(payload)
		headers = { ["Content-Type"] = "application/json" }
	end
	local opts = {
		Url = url,
		Method = "POST",
		Headers = headers,
		Body = body,
	}
	local fn = nil
	if type(request) == "function" then
		fn = request
	elseif type(http_request) == "function" then
		fn = http_request
	end
	if not fn then
		return false, "executor sem suporte a HTTP (request/http_request)"
	end
	local ok, res = pcall(fn, opts)
	if not ok then
		return false, tostring(res)
	end
	if type(res) == "table" then
		local code = tonumber(res.StatusCode or res.Status or res.status or res.statusCode)
		if res.Success == false or (code and (code < 200 or code >= 300)) then
			local corpo = tostring(res.Body or ""):sub(1, 200)
			return false, "HTTP " .. tostring(code or "?") .. " " .. tostring(res.StatusMessage or res.Status or ""):sub(1, 80) .. (corpo ~= "" and (" — " .. corpo) or ""), code, corpo
		end
		return true, code or "ok"
	end
	return true, tostring(res)
end

local function processarFila()
	if workerRodando then
		return
	end
	workerRodando = true
	task.spawn(function()
		while #fila > 0 do
			local item = table.remove(fila, 1)
			estado.fila = #fila
			local url = trim(config.url)
			if config.ativo == true or item.forcar then
				if not urlValida(url) then
					estado.status = "URL do webhook inválida ou não configurada (aba Configs)"
					estado.ultimoErro = estado.status
					estado.falhas += 1
				else
					local ok, err, code, corpo = postar(url, item.payload)
					if not ok and (tonumber(code) == 429 and not item.retentou) then
						-- rate limit do Discord: espera o retry_after (ou 1.5s) e tenta de novo uma vez
						local espera = 1.5
						local okJson, dados = pcall(function()
							return HttpService:JSONDecode(corpo or "")
						end)
						if okJson and type(dados) == "table" and tonumber(dados.retry_after) then
							espera = math.clamp(tonumber(dados.retry_after), 0.5, 10)
						end
						item.retentou = true
						task.wait(espera)
						table.insert(fila, 1, item)
						estado.fila = #fila
					elseif ok then
						estado.enviadas += 1
						estado.ultimoEnvio = item.descricao
						estado.ultimoErro = ""
						estado.status = "enviado: " .. item.descricao
						log("enviado: " .. item.descricao)
					else
						estado.falhas += 1
						estado.ultimoErro = tostring(err)
						estado.status = "falha (" .. item.descricao .. "): " .. tostring(err):sub(1, 180)
						log("falha (" .. item.descricao .. "): " .. tostring(err):sub(1, 200))
					end
				end
			end
			if #fila > 0 then
				task.wait(CONFIG.IntervaloFila)
			end
		end
		workerRodando = false
	end)
end

local function montarEmbed(titulo, descricao, cor, campos, rodape)
	local embed = {
		title = tostring(titulo or "OG FARM"),
		description = tostring(descricao or ""),
		color = tonumber(cor) or 0x8A2BE2,
		footer = { text = tostring(rodape or "OG FARM") },
		timestamp = DateTime.now():ToIsoDate(),
	}
	if bannerBytes then
		-- anexo enviado junto com a mensagem (files[0] = ogfarm_banner.jpg)
		embed.image = { url = "attachment://" .. NOME_ARQUIVO_BANNER }
	elseif type(CONFIG.ImagemBanner) == "string" and CONFIG.ImagemBanner ~= "" then
		-- fallback: URL externa (usada só se o arquivo local não existir no executor)
		embed.image = { url = CONFIG.ImagemBanner }
	end
	if type(campos) == "table" and #campos > 0 then
		local limpos = {}
		for _, c in ipairs(campos) do
			if type(c) == "table" and c.name and c.value ~= nil and tostring(c.value) ~= "" then
				table.insert(limpos, {
					name = tostring(c.name):sub(1, 256),
					value = tostring(c.value):sub(1, 1024),
					inline = c.inline == true,
				})
			end
		end
		if #limpos > 0 then
			embed.fields = limpos
		end
	end
	return { username = "OG FARM", embeds = { embed } }
end

local function enfileirar(payload, descricao, forcar)
	if #fila >= CONFIG.MaxFila then
		table.remove(fila, 1) -- descarta o mais antigo para não acumular
	end
	table.insert(fila, { payload = payload, descricao = tostring(descricao or "notificação"), forcar = forcar == true })
	estado.fila = #fila
	processarFila()
end

-- Envia um embed (fila assíncrona). Retorna ok se entrou na fila.
local function enviar(titulo, descricao, cor, campos, rodape, forcar)
	if not forcar and config.ativo ~= true then
		estado.status = "webhook desligado (aba Configs)"
		return false, "desligado"
	end
	local url = trim(config.url)
	if not urlValida(url) then
		estado.status = "URL do webhook não configurada (aba Configs)"
		return false, "sem URL"
	end
	local payload = montarEmbed(titulo, descricao, cor, campos, rodape)
	enfileirar(payload, titulo, forcar)
	return true
end

local function enviarTeste()
	local url = trim(config.url)
	if not urlValida(url) then
		estado.status = "cole a URL do webhook na aba Configs primeiro"
		estado.ultimoErro = estado.status
		return false, estado.status
	end
	estado.status = "enviando teste..."
	return enviar(
		"✅ Teste do OG FARM",
		"Webhook configurado com sucesso! Você vai receber aqui avisos de pets míticos/secret, resultado da trial e level up do personagem.",
		0x8A2BE2,
		{
			{ name = "Pets míticos/secret", value = config.pets == true and "Ligado" or "Desligado", inline = true },
			{ name = "Resultado da trial", value = config.trial == true and "Ligado" or "Desligado", inline = true },
			{ name = "Level up", value = config.level == true and "Ligado" or "Desligado", inline = true },
		},
		"OG FARM • teste",
		true
	)
end

--[[ ---------- Pets míticos / secret (via PetsJson) ---------- ]]

local conhecidos = {}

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

-- Marca os pets já existentes como conhecidos (não notifica os antigos)
for _, p in ipairs(lerPets()) do
	if type(p) == "table" and p.u then
		conhecidos[p.u] = true
	end
end

local function bannerDoPet(b, id)
	if b and b.banner then
		return tostring(b.banner)
	end
	if GachaData and type(GachaData.bannerOf) == "function" then
		local ok, res = pcall(GachaData.bannerOf, id)
		if ok and res then
			return tostring(res)
		end
	end
	return nil
end

-- Retorna dados da raridade se o pet for Mítico+ (rank >= 5) ou secret; senão nil
local function raridadeRara(b, id)
	if type(b) ~= "table" then
		return nil
	end
	local rank = tonumber(b.rank) or 1
	local secret = b.secret == true
	local shiny = b.shiny == true
	if rank < 5 and not secret then
		return nil
	end
	local rinfo = GachaData and GachaData.Rarities and GachaData.Rarities[rank]
	local raridade = (rinfo and rinfo.name) or ("Rank " .. tostring(rank))
	local nome = tostring(b.name or id or "?")
	if shiny and not nome:lower():find("shiny", 1, true) then
		nome = nome .. " (Shiny)"
	end
	local banner = bannerDoPet(b, id)
	return {
		rank = rank,
		nome = nome,
		raridade = raridade,
		secret = secret,
		shiny = shiny,
		banner = banner,
		mundo = NOMES_BANNER[banner] or (banner and tostring(banner)) or "?",
	}
end

local function notificarPetRaro(p, b, info)
	if config.ativo ~= true or config.pets ~= true then
		return
	end
	local titulo
	if info.secret then
		titulo = "🚨 PET SECRET — " .. info.nome
	else
		titulo = "✨ PET " .. string.upper(info.raridade) .. " — " .. info.nome
	end
	local cor = info.secret and 0xEB2D2D or corDeRaridade(info.rank)
	local tags = { info.raridade }
	if info.secret then
		table.insert(tags, "SECRET")
	end
	if info.shiny then
		table.insert(tags, "Shiny")
	end
	local owned = LocalPlayer:GetAttribute("FightersOwned")
	local invMax = LocalPlayer:GetAttribute("InvMax")
	local campos = {
		{ name = "Raridade", value = table.concat(tags, " • "), inline = true },
		{ name = "Nível", value = "Nv " .. tostring(p.l or 1), inline = true },
		{ name = "Mundo / Banner", value = tostring(info.mundo), inline = true },
		{ name = "Inventário", value = tostring(owned or "?") .. "/" .. tostring(invMax or "?"), inline = true },
	}
	enviar(
		titulo,
		string.format("**%s** saiu no giro de **%s**!", info.nome, tostring(info.mundo)),
		cor,
		campos,
		"OG FARM • Gacha"
	)
end

local function aoMudarPets()
	local pets = lerPets()
	local novos = {}
	for _, p in ipairs(pets) do
		if type(p) == "table" and p.u and not conhecidos[p.u] then
			conhecidos[p.u] = true
			table.insert(novos, p)
		end
	end
	if #novos == 0 then
		return
	end
	if config.ativo ~= true or config.pets ~= true then
		return
	end
	local byId = GachaData and GachaData.byId
	if type(byId) ~= "table" then
		return
	end
	for _, p in ipairs(novos) do
		local b = byId[p.f]
		local info = raridadeRara(b, p.f)
		if info then
			notificarPetRaro(p, b, info)
		end
	end
end

--[[ ---------- Trial (TrialState) ---------- ]]

local function notificarTrial(resultado)
	if config.ativo ~= true or config.trial ~= true then
		return
	end
	local vitoria = resultado.victory == true
	local sala = tonumber(resultado.room) or estado.salaMax or 0
	local tempo = tonumber(resultado.time) or 0
	local dano = tonumber(resultado.dmg) or 0
	local kills = tonumber(resultado.kills) or 0

	local yenTotal = 0
	local gotas = {}
	local linhas = {}
	local rows = type(resultado.rows) == "table" and resultado.rows or {}
	for _, row in ipairs(rows) do
		if type(row) == "table" then
			local y = tonumber(row.yen) or 0
			yenTotal += y
			local drops = type(row.drops) == "table" and row.drops or {}
			for j, q in ipairs(drops) do
				gotas[j] = (gotas[j] or 0) + (tonumber(q) or 0)
			end
			if #linhas < 8 then
				table.insert(linhas, string.format("• **%s** — %s ¥ • %s dmg", tostring(row.name or "?"), fmtNum(y), fmtNum(row.dmg or 0)))
			end
		end
	end
	local gotasTexto = "-"
	if #gotas > 0 then
		local partes = {}
		for j = 1, #gotas do
			table.insert(partes, fmtNum(gotas[j]))
		end
		gotasTexto = table.concat(partes, " / ")
	end

	local titulo = vitoria and "🏆 TRIAL — VITÓRIA!" or "💀 TRIAL — DERROTA"
	local cor = vitoria and 0x2ECC71 or 0xE74C3C
	local descricao = string.format(
		"%s\n**Sala (wave) alcançada:** %s\n**Tempo:** %s\n**Yen farmado:** %s ¥\n**Dano total:** %s\n**Abates:** %s",
		vitoria and "A trial foi concluída com vitória!" or "A trial terminou em derrota.",
		tostring(sala),
		fmtTempo(tempo),
		fmtNum(yenTotal),
		fmtNum(dano),
		fmtNum(kills)
	)
	if #linhas > 0 then
		descricao = descricao .. "\n\n**Jogadores:**\n" .. table.concat(linhas, "\n")
	end
	local campos = {
		{ name = "Resultado", value = vitoria and "VITÓRIA" or "DERROTA", inline = true },
		{ name = "Sala / Wave", value = tostring(sala), inline = true },
		{ name = "Tempo", value = fmtTempo(tempo), inline = true },
		{ name = "Yen farmado", value = fmtNum(yenTotal) .. " ¥", inline = true },
		{ name = "Dano total", value = fmtNum(dano), inline = true },
		{ name = "Gotas", value = gotasTexto, inline = true },
	}
	enviar(titulo, descricao, cor, campos, "OG FARM • Trial")
end

--[[ ---------- Level up do personagem ---------- ]]

local function notificarLevelUp(antigo, novo)
	if config.ativo ~= true or config.level ~= true then
		return
	end
	local xp = LocalPlayer:GetAttribute("XP")
	local xpMax = LocalPlayer:GetAttribute("XPMax")
	local mundo = NOMES_MUNDO[tonumber(LocalPlayer:GetAttribute("World"))] or ("Mundo " .. tostring(LocalPlayer:GetAttribute("World")))
	local campos = {
		{ name = "Nível", value = string.format("%d → %d", antigo, novo), inline = true },
		{ name = "XP", value = string.format("%s / %s", fmtNum(xp or 0), fmtNum(xpMax or 0)), inline = true },
		{ name = "Mundo", value = mundo, inline = true },
	}
	enviar(
		"🆙 LEVEL UP!",
		string.format("**%s** subiu de nível: **Nv %d → Nv %d**", tostring(LocalPlayer.DisplayName or LocalPlayer.Name), antigo, novo),
		0x8A2BE2,
		campos,
		"OG FARM • Level up"
	)
end

--[[ ---------- Conexões ---------- ]]

local conexoes = {}

local function conectar(sinal, fn)
	local ok, conn = pcall(function()
		return sinal:Connect(fn)
	end)
	if ok and conn then
		table.insert(conexoes, conn)
	end
end

-- 1) Pets novos (PetsJson)
conectar(LocalPlayer:GetAttributeChangedSignal("PetsJson"), function()
	local ok, erro = pcall(aoMudarPets)
	if not ok then
		log("erro ao checar pets novos: " .. tostring(erro))
	end
end)

-- 2) TrialState: acompanha a sala e captura o resultado final
local TrialState = ReplicatedStorage:WaitForChild("TrialState", 10)
if TrialState then
	conectar(TrialState.OnClientEvent, function(dados)
		if type(dados) ~= "table" then
			return
		end
		if dados.result then
			local ok, erro = pcall(notificarTrial, dados.result)
			if not ok then
				log("erro ao notificar trial: " .. tostring(erro))
			end
			estado.salaMax = 0
			return
		end
		local fase = tostring(dados.phase or "")
		if fase == "start" then
			estado.salaMax = 0
		end
		local sala = tonumber(dados.room) or 0
		if sala > estado.salaMax then
			estado.salaMax = sala
		end
	end)
end

-- 3) Level up do personagem (atributo Level)
local nivelAnterior = tonumber(LocalPlayer:GetAttribute("Level")) or 1
conectar(LocalPlayer:GetAttributeChangedSignal("Level"), function()
	local novo = tonumber(LocalPlayer:GetAttribute("Level")) or nivelAnterior
	if novo > nivelAnterior then
		local ok, erro = pcall(notificarLevelUp, nivelAnterior, novo)
		if not ok then
			log("erro ao notificar level up: " .. tostring(erro))
		end
	end
	nivelAnterior = novo
end)

-- status inicial
if not urlValida(config.url) then
	estado.status = "URL do webhook não configurada (aba Configs)"
elseif config.ativo ~= true then
	estado.status = "webhook desligado (aba Configs)"
else
	estado.status = "pronto — URL configurada"
end

local API = {
	config = config,
	estado = estado,
	enviar = enviar,
	enviarTeste = enviarTeste,
	postar = postar,
	montarEmbed = montarEmbed,
	urlValida = urlValida,
	notificarTrial = notificarTrial,
	raridadeRara = raridadeRara,
	fmtNum = fmtNum,
	aoAlterarUrl = function()
		if not urlValida(config.url) then
			estado.status = trim(config.url) == "" and "URL do webhook não configurada (aba Configs)"
				or "URL inválida — cole a URL completa do webhook do Discord"
		elseif config.ativo ~= true then
			estado.status = "webhook desligado (aba Configs)"
		else
			estado.status = "pronto — URL configurada"
		end
	end,
	destroy = function()
		for _, c in ipairs(conexoes) do
			pcall(function()
				c:Disconnect()
			end)
		end
		conexoes = {}
		fila = {}
		estado.fila = 0
	end,
}

genv.WebhookNotify = API

log(string.format(
	"carregado. url=%s | ativo=%s | pets=%s trial=%s level=%s | GachaData=%s | banner=%s",
	tostring(urlValida(config.url)),
	tostring(config.ativo),
	tostring(config.pets),
	tostring(config.trial),
	tostring(config.level),
	tostring(GachaData ~= nil),
	temBannerLocal and ("anexo local " .. tostring(#bannerBytes) .. " bytes") or "fallback URL externa"
))

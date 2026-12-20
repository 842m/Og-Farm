--[[
    OG FARM — loader
    ---------------------------------------------------------------------------
    Carrega todos os scripts do repositório no GitHub, na ordem correta.

    Depois de publicar no GitHub, troque SEU_USUARIO e SEU_REPO pelos seus dados
    (ou troque a URL base por outra URL raw onde os scripts estiverem hospedados).
]]

local BASE = "https://raw.githubusercontent.com/SEU_USUARIO/SEU_REPO/main/"

local ARQUIVOS = {
	"scripts/auto_ataque_pets.luau",
	"scripts/autoclick_rapido.luau",
	"scripts/auto_quest.luau",
	"scripts/auto_trial.luau",
	"scripts/auto_egg.luau",
	"scripts/webhook_notify.luau",
	"scripts/gui_auto.luau",
}

for _, caminho in ipairs(ARQUIVOS) do
	local url = BASE .. caminho
	local ok, codigo = pcall(function()
		return game:HttpGet(url, true)
	end)
	if ok and type(codigo) == "string" and #codigo > 0 then
		local fn, erro = loadstring(codigo, caminho)
		if fn then
			local okExec, err = pcall(fn)
			if not okExec then
				warn("[OG FARM] erro ao executar " .. caminho .. ": " .. tostring(err))
			end
		else
			warn("[OG FARM] erro de sintaxe em " .. caminho .. ": " .. tostring(erro))
		end
	else
		warn("[OG FARM] falha ao baixar " .. url .. ": " .. tostring(codigo))
	end
	task.wait(0.15)
end

print("[OG FARM] scripts carregados.")

# OG FARM

Suite de scripts client-side em Luau para automatizar o farm de um jogo Roblox (anime), com painel **Luna Interface Suite** (tema preto + roxo) e notificações por **webhook do Discord**.

> Uso por sua conta e risco. Os scripts rodam no cliente (executor) e podem parar de funcionar quando o jogo atualizar. Respeite os Termos de Uso da Roblox e do jogo.

## Recursos

### Aba Farm
- **Auto Ataque (pets)** — pets atacam automaticamente o inimigo no raio configurado (clique + fallback pela Ação Boss "ATAQUE"), com círculo da área e destaque no alvo. Tecla **X** liga/desliga.
- **Auto Click** — pressiona o botão **Clique** no ritmo do jogo (0,11 s), só com ataque ativo e com pulso visual do botão. Tecla **C** liga/desliga.
- **Auto Quest** — faz quests dos mundos (Dragon Ball e Naruto): aceita no NPC, mata os inimigos da etapa, entrega/recebe recompensa. O personagem fica **flutuando embaixo do chão** (invisível) enquanto mata, com a câmera acima do chão.

### Aba Eggs
- **Girar estrela (gacha)** — escolhe o mundo (Dragon Ball, Naruto, JoJo, Natal) e abre estrelas automaticamente, respeitando o cooldown do servidor (~3 s), saldo e inventário.
- **Auto Fusão** — escolhe o pet que ganha XP; cada personagem tirado no giro vira comida para ele (`PetAction "fuse"`). A lista de pets atualiza sozinha.
- **Prioridade da trial** — enquanto o Auto Trial está entrando/na trial, o Auto Egg e o Auto Quest pausam e soltam o personagem; depois da trial o Egg retoma.

### Aba Trial
- **Auto Trial** — entra na trial quando o pad abre, teleporta para a sala, fica embaixo do chão seguindo o inimigo mais forte, avança pelos portais e pressiona prompts/botões automaticamente.

### Aba Configs
- **Anti AFK** — aperta F13/F14 alternando a cada ~40 s (não abre menus do Roblox).
- **Remover névoa**, **Aumentar velocidade** e **Pular mais alto** (com sliders).
- **Códigos** — botão "Coletar todos os códigos" resgata `Release`, `SorryForShutdown`, `4kCCU!`, `2KCCU!` (e mostra o resultado de cada um).
- **Webhook (notificações no Discord)** — cola a URL do webhook do seu canal e recebe avisos de:
  - **Pets míticos / secret** (rank 5+ ou `secret = true`);
  - **Resultado da trial** (vitória/derrota, sala/wave alcançada, tempo, dano, abates, Yen farmado e gotas);
  - **Level up do personagem**.
  Todas as mensagens vão com a imagem do banner anexada.

### Atalhos
- **Shift Direito** — minimiza/restaura o painel.
- **X** — Auto Ataque; **C** — Auto Click.

## Estrutura do repositório

```
og-farm-github/
├── loader.luau                 # carrega todos os scripts via GitHub (edite a URL)
├── README.md
├── assets/
│   ├── webhook_banner.jpg      # imagem do banner original
│   └── ogfarm_banner.b64       # mesmo banner em base64 (usado pelo webhook)
└── scripts/
    ├── auto_ataque_pets.luau
    ├── autoclick_rapido.luau
    ├── auto_quest.luau
    ├── auto_trial.luau
    ├── auto_egg.luau
    ├── webhook_notify.luau
    └── gui_auto.luau
```

## Como usar

1. Rode os scripts **nesta ordem** (ou use o `loader.luau`):
   1. `scripts/auto_ataque_pets.luau`
   2. `scripts/autoclick_rapido.luau`
   3. `scripts/auto_quest.luau`
   4. `scripts/auto_trial.luau`
   5. `scripts/auto_egg.luau`
   6. `scripts/webhook_notify.luau`
   7. `scripts/gui_auto.luau` (carrega o painel Luna; baixa a biblioteca do GitHub, então precisa de internet)
2. Abra o painel **OG FARM** e configure pelos toggles (eles ficam sincronizados com as teclas X/C).

### Usando o loader
O `loader.luau` já está configurado para este repositório. Basta executar no executor:

```lua
loadstring(game:HttpGet("https://raw.githubusercontent.com/842m/Og-Farm/main/loader.luau"))()
```

Se você fizer fork ou mudar de repositório, troque no `loader.luau`:

```lua
local BASE = "https://raw.githubusercontent.com/842m/Og-Farm/main/"
```

## Banner do webhook
O `webhook_notify.luau` procura o arquivo `ogfarm_banner.b64` na **workspace do executor** (`readfile("ogfarm_banner.b64")`) e envia a imagem anexada em cada mensagem (assim o Discord sempre exibe o banner, sem depender de hospedagem externa).

- **Real (PC):** copie `assets/ogfarm_banner.b64` para a workspace do Real (pasta usada pelo `readfile`/`writefile` do executor).
- **Xeno (PC):** copie `assets/ogfarm_banner.b64` para a workspace do Xeno.
- **Delta (mobile):** copie `assets/ogfarm_banner.b64` para a workspace do Delta.
- Se o arquivo não existir, o script tenta a URL externa definida em `CONFIG.ImagemBanner` (pode não renderizar no Discord, por isso prefira o arquivo).

## Configurando o webhook
1. No Discord, vá em **Configurações do canal → Integrações → Webhooks → Novo Webhook** e copie a URL.
2. No painel, aba **Configs → Webhook (notificações no Discord)**, cole a URL no campo e clique em **Enviar teste no webhook**.
3. Ligue/desligue cada tipo de aviso pelos toggles da mesma seção.

## Compatibilidade com executores
Requisitos: `loadstring`, `game:HttpGet`, `getgenv`, `gethui` (tem fallback para `CoreGui`) e, para o webhook, `request` ou `http_request` + `readfile`.

- **Real (PC):** testado, funciona completo.
- **Xeno (PC):** deve funcionar completo (copie o `ogfarm_banner.b64` para a workspace).
- **Delta (mobile/Android):** funciona a parte principal; no celular não existem as teclas X/C, RightShift nem F13/F14 — use os toggles pelo toque e o botão de minimizar da janela; o Anti-AFK usa o fallback `VirtualUser` se `keypress` não existir.
- Outros executores de PC com essas APIs (Wave, Solara, AWP, Swift etc.) também funcionam.

## Observações
- O `auto_egg` usa o atributo `PetsJson` do jogador para descobrir os pets novos e o `SummonRF` para girar (quantidade 1, ou 3 com o gamepass `GP_multi`).
- O cooldown do servidor do gacha (~3 s entre giros) é respeitado por um espaçamento adaptativo.
- Não use vários loops de TP ao mesmo tempo: a trial tem prioridade sobre o Auto Egg e o Auto Quest.

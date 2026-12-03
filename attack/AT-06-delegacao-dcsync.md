# AT-06 · Delegação sem restrições → DCSync

> Sexto e último passo da cadeia — compromisso total e persistente do domínio. Só no laboratório.

| | |
| --- | --- |
| **Vulnerabilidade ligada** | VULN-005 (WS01 de confiança para delegação — unconstrained) |
| **Técnica ATT&CK** | T1187 Forced Authentication · T1558 Steal or Forge Kerberos Tickets · T1003.006 DCSync |
| **Tática** | TA0006 Credential Access · TA0004 Privilege Escalation · TA0003 Persistence |
| **Máquina de origem → destino** | KALI → WS01 → DC01 |
| **Data e hora (UTC)** | 2026-11-29, ~19:10–19:18 |
| **Cópia limpa usada** | Laboratório ao vivo (alterações de laboratório revertidas no fim — ver "Limpeza") |

## Objetivo

Transformar o controlo de uma estação (WS01) em controlo **permanente** de todo o domínio, explorando a delegação sem restrições: fazer o Controlador de Domínio autenticar-se na WS01, roubar o seu bilhete Kerberos e, com ele, replicar a base de dados de credenciais do domínio (DCSync), incluindo a `krbtgt`.

## Ponto de partida

Admin na WS01. Esse acesso vem da cadeia: `svc-backup` (AT-02) → `adm.ti` (AT-03), e a `adm.ti` pertence ao `Admins-TI`, que é administrador local da WS01 (configuração realista do cenário). Este caminho é **independente do ESC1** (AT-04).

## O que fizeste

**Porque funciona:** a "delegação sem restrições" (unconstrained) faz com que, quando *qualquer* conta se autentica por Kerberos na WS01, a WS01 receba e guarde em memória o **TGT** dessa conta — um bilhete que permite agir como ela. Se obrigarmos o **DC** a autenticar-se na WS01, ficamos com o TGT do `DC01$`. E uma conta de Controlador de Domínio pode pedir replicação (DCSync), logo podemos extrair todas as passwords do domínio.

1. **Confirmar a delegação** — `nxc ldap ... --trusted-for-delegation` mostrou o `WS01$` na lista.

2. **Vigiar como SYSTEM** — o Rubeus a correr na WS01 como **SYSTEM** (via tarefa agendada), à espera de novos TGTs. (Como admin normal não chega — não lê a sessão de logon do `DC01$`.)

3. **Coagir o DC** — a partir do Kali, `nxc coerce_plus` obrigou o DC a ligar-se à WS01 (DFSCoerce e PetitPotam com sucesso).

4. **Capturar** — o Rubeus apanhou o TGT do `DC01$`, com o flag **`forwarded`** — a prova de que é o bilhete delegado.

5. **DCSync** — levei o bilhete para o Kali, converti-o e pedi replicação ao DC:

   ```text
   impacket-ticketConverter dc01.kirbi dc01.ccache
   impacket-secretsdump -k -no-pass ... -just-dc-user krbtgt 'ribeira.test/DC01$@DC01.ribeira.test'
   -> krbtgt:502:...:********:::  + chaves AES
   ```

### O diagnóstico (a parte mais instrutiva)

A captura não funcionou à primeira. O caminho até lá ensina mais do que o sucesso:

- **Falso problema (NTLM vs Kerberos):** a coação dizia "Exploit Success" mas nada era capturado. A primeira hipótese foi autenticação NTLM (que não transporta TGT).
- **Pista decisiva:** não havia **nenhum evento 4624** do `DC01$` na WS01. Ou seja, o DC nem sequer chegava a autenticar-se — a ligação não aterrava.
- **Causa real:** a **firewall da WS01** recusava a ligação de entrada do DC (a mesma firewall que impedia o Kali de a ver no início). O "Exploit Success" do lado da coação não garante nada: a vítima tem de conseguir mesmo ligar-se ao host com delegação.
- **Resolução:** abrir a firewall da WS01 (alteração de laboratório). A partir daí, o `DC01$` autenticou-se, a delegação guardou o TGT, e o Rubeus apanhou-o.

**Lição:** confirmar os pré-requisitos de rede antes de culpar a técnica. A ausência de um evento esperado (4624) foi mais informativa do que qualquer mensagem de "sucesso".

## Resultado

O atacante tem o **hash e as chaves AES da `krbtgt`** — a chave-mestra do domínio. Com ela forjam-se *Golden Tickets*: bilhetes para qualquer identidade (incluindo Domain Admin) que sobrevivem a mudanças de password. É o **compromisso total e persistente** do domínio `ribeira.test`, por um caminho independente do AT-04.

## Evidência

Em `attack/evidence/AT-06/` (TGT e hashes redigidos):

| Ficheiro | O que mostra |
| --- | --- |
| `01-coercao-captura.txt` | coação do DC, captura do TGT `DC01$` (flag `forwarded`) e o diagnóstico da firewall |
| `02-dcsync.txt` | conversão do bilhete e DCSync a extrair a `krbtgt` |
| `03-tgt-dc01-forwarded.png` | o TGT do `DC01$` capturado na WS01, com o flag `forwarded` (prova da delegação) |

## O que o defensor vê

| Onde | Evento | O que mostra |
| --- | --- | --- |
| WS01, Security | **4624** (tipo 3, Kerberos) | `DC01$` a autenticar-se na WS01 — um DC a ligar-se a uma estação é anómalo |
| DC01, Security | **4662** / **4928/4929** | operação de replicação (DCSync) pedida por `DC01$` de forma anómala |
| DC01 | pedidos de TGS para `cifs/WS01` | o DC a pedir ticket para a estação, com delegação |

O sinal mais forte é a **replicação pedida fora do padrão**: o DCSync usa privilégios de replicação que só os DCs deviam exercer, entre si. Uma replicação "do DC01$ para o DC01$" despoletada a partir de uma estação é o indicador. Janela a exportar: **19:10–19:18 WET**.

## Limpeza (alterações de laboratório a reverter)

Para o AT-06 fizemos três alterações na WS01 que **têm de ser repostas** (e documentadas):
- Defender (proteção em tempo real + Tamper Protection) — desligado para correr o Rubeus.
- Firewall da WS01 — desligada para a coação aterrar.
- `C:\Tools\Rubeus.exe`, `C:\Tools\tgt.txt` e a tarefa `RubeusMon` — ferramentas do atacante.

Todas repostas/removidas após a recolha de evidências (ver `hardening/` na semana 4 para a correção definitiva).

## Deteção e correção

- **Regra Sigma:** `detections/sigma/delegacao_sem_restricoes.yml` (estado: feita e testada — make check 8/8, CI verde) — 4662/replicação pedida por conta não-DC, e/ou 4624 de um DC numa estação.
- **Correção:** `hardening/` (semana 4) — remover a delegação sem restrições (usar constrained/RBCD, ou marcar contas sensíveis como "não pode ser delegada"), pôr DCs e contas privilegiadas no grupo **Protected Users**, aplicar modelo de administração por camadas (tiering), LAPS, e não pôr grupos de TI como admins locais dos postos.
- **Re-teste:** repetir a coação + captura depois da correção e confirmar que já não há TGT do `DC01$` para apanhar.

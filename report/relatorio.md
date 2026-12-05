---
title: "Relatório de teste de intrusão: Ribeira Soluções Digitais, Lda."
subtitle: "Teste interno ao Active Directory (assumed breach)"
author: "Lucas Bacco"
date: "Dezembro de 2026"
lang: pt-PT
---

# Resumo executivo

**Âmbito.** Teste de intrusão interno ao domínio Active Directory `ribeira.test` (três máquinas de laboratório), a partir da conta de um funcionário sem privilégios — um cenário de *assumed breach* (assume-se que um atacante já obteve o acesso de um colaborador, por exemplo por *phishing*).

**Conclusão.** Um atacante com a conta de um único funcionário sem privilégios consegue tomar o controlo total e permanente do domínio — por **dois caminhos independentes**. O caminho mais curto precisa de **um só passo**: um modelo de certificado mal configurado entrega diretamente a identidade de administrador. Uma vez comprometido o domínio, o atacante obtém a chave-mestra (`krbtgt`), o que lhe permite voltar a entrar quando quiser, mesmo depois de as palavras-passe serem mudadas.

**Risco para o negócio.** Controlar o domínio significa, na prática, acesso a todos os ficheiros, sistemas e contas de correio da empresa, a capacidade de implantar *ransomware* em toda a rede de uma só vez, e um acesso persistente que sobrevive à resposta a um incidente — enquanto a chave-mestra `krbtgt` não for rodada, um processo delicado e disruptivo. Para uma empresa como a Ribeira, um incidente destes pode significar paragem de operações, perda de dados e obrigações legais de notificação.

| Gravidade | Achados |
| --- | --- |
| Crítica | 1 |
| Alta | 3 |
| Média | 1 |
| Baixa | 0 |
| Informativa | 0 |

**As três ações mais importantes:**

1. **Corrigir o modelo de certificado AD CS (F-01).** É o caminho mais curto para administrador do domínio — um único erro de configuração. Tirar a opção que deixa o requerente escolher o nome, exigir aprovação e limitar quem se pode inscrever.
2. **Separar a administração por camadas e proteger as contas privilegiadas (F-02, F-03, F-04).** Introduzir um modelo de *tiering*, pôr os administradores no grupo *Protected Users*, e deixar de usar o grupo de suporte como administrador das estações. É o que corta a cadeia "conta de funcionário → administrador" na raiz.
3. **Desligar os protocolos de resolução de nomes legados (F-05) em todo o domínio por GPO.** LLMNR, NBT-NS e MDNS permitem capturar credenciais na rede local e não têm defesa por deteção — previnem-se.

> **Nota.** Todos os cinco achados deste relatório foram **corrigidos e o ataque repetido para provar a correção** durante o próprio teste (ver a coluna "Estado" e a secção de re-teste de cada achado). As recomendações referem-se à aplicação destas correções em produção e à defesa em profundidade que fica por acrescentar.

# Âmbito e metodologia

| | |
| --- | --- |
| Cliente | Ribeira Soluções Digitais, Lda. (fictícia) |
| Tipo de teste | Interno, *assumed breach*, caixa cinzenta |
| Sistemas em âmbito | DC01 (controlador de domínio), WS01 (estação) e a rede 192.168.64.0/24 |
| Fora de âmbito | O computador anfitrião, redes externas e a internet |
| Período | Testes: 29 de novembro de 2026. Correção e prova: 3 a 5 de dezembro de 2026 |
| Testador | Lucas Bacco |

O teste partiu da credencial de uma funcionária sem privilégios (`ana.teste`) e seguiu as fases do **MITRE ATT&CK**: reconhecimento, acesso a credenciais, escalada de privilégios e persistência. Cada achado indica a técnica ATT&CK respetiva. As ferramentas usadas estão no Apêndice A; a cronologia no Apêndice B.

Todo o trabalho foi feito como código e é reproduzível: o laboratório é montado por Ansible, cada passo de ataque está documentado em `attack/`, cada regra de deteção em `detections/` (testada automaticamente), e cada correção em `hardening/`, com a evidência do antes e do depois.

## Classificação de gravidade

A gravidade usa o **CVSS 3.1** (o vetor completo está em cada achado). As faixas são as do padrão:

| Gravidade | Pontuação CVSS |
| --- | --- |
| Crítica | 9.0 a 10.0 |
| Alta | 7.0 a 8.9 |
| Média | 4.0 a 6.9 |
| Baixa | 0.1 a 3.9 |
| Informativa | 0.0 |

## Limitações do teste

O teste foi feito num laboratório controlado de três máquinas e parte de pressupostos que o enquadram:

- **Assumed breach:** assume-se um acesso inicial já obtido (a conta da `ana.teste`). A forma de o obter (*phishing*, fuga de credenciais) não foi testada.
- **Âmbito reduzido:** um controlador de domínio e uma estação. Num domínio real haveria mais máquinas, contas e relações de confiança; nem todas as ACLs, modelos de certificado e delegações foram verificados exaustivamente — foram explorados os caminhos que levam ao objetivo.
- **Fora de âmbito:** vetores físicos, sem fios, de engenharia social e a partir do exterior da rede.
- **Ambiente de laboratório:** defesas de produção como EDR, monitorização contínua e segmentação de rede não estavam presentes. Em sentido inverso, para o passo da delegação (F-04) foi preciso desligar temporariamente a firewall e o antivírus do WS01 — alterações documentadas e repostas no fim.

Estas limitações delimitam o que o teste cobriu, mas não reduzem a gravidade dos achados: todos foram confirmados ao vivo.

# Resumo dos achados

| ID | Achado | Gravidade | CVSS | Estado |
| --- | --- | --- | --- | --- |
| F-01 | Modelo de certificado AD CS permite forjar identidades (ESC1) | Crítica | 9.9 | Corrigido e provado |
| F-02 | Conta de serviço com palavra-passe fraca e cifra RC4 (Kerberoasting) | Alta | 8.8 | Corrigido e provado |
| F-03 | Grupo de suporte pode repor a palavra-passe de um administrador | Alta | 8.8 | Corrigido e provado |
| F-04 | Estação de trabalho de confiança para delegação (unconstrained) | Alta | 8.0 | Corrigido e provado |
| F-05 | Protocolos de nomes legados e NTLMv1 ativos | Média | 6.4 | Corrigido e provado |

```{=typst}
#pagebreak(weak: true)
```

# Cadeia de ataque

A partir da conta da `ana.teste`, uma funcionária sem privilégios, há **dois caminhos independentes** até ao controlo total do domínio:

```
  ana.teste — funcionária sem privilégios (assumed breach)
      |
      |--- CAMINHO A — cadeia de 4 elos --------------------------------+
      |      F-02  Kerberoasting  ->  svc-backup (conta de serviço)     |
      |      F-03  Abuso de ACL   ->  adm.ti (admin de TI)              |
      |            ( a adm.ti é administradora local do WS01 )          |
      |      F-04  Delegação      ->  bilhete do DC01$  ->  DCSync      |
      |                                                                 |
      |--- CAMINHO B — atalho de 1 elo ---------------------------------+
      |      F-01  AD CS ESC1     ->  certificado de "administrator"    |
      |                                                                 |
      +------------->  DOMAIN ADMIN + chave-mestra krbtgt  <------------+
                       (controlo total e persistente do domínio)
```

**Caminho A — a cadeia principal (quatro elos):**

1. **Kerberoasting (F-02):** a `ana.teste` pede um bilhete Kerberos da conta de serviço `svc-backup` e parte a sua palavra-passe fraca offline.
2. **Abuso de ACL (F-03):** a `svc-backup` pertence ao grupo `Suporte-TI`, que tem o direito de **repor a palavra-passe** da conta de administração `adm.ti`. O atacante repõe-na e passa a controlar a `adm.ti`.
3. **Administrador local da estação:** a `adm.ti` é administradora local do WS01 (o grupo `Admins-TI` é admin local dos postos).
4. **Delegação → domínio (F-04):** o WS01 está marcado como "de confiança para delegação". O atacante, já admin no WS01, obriga o controlador de domínio a autenticar-se nele, rouba o seu bilhete Kerberos e replica a base de dados de credenciais do domínio (DCSync), incluindo a chave-mestra `krbtgt`.

**Caminho B — o atalho (um elo):**

- **AD CS ESC1 (F-01):** a `ana.teste` pede ao serviço de certificados um certificado "em nome do" Administrator e usa-o para autenticar como administrador do domínio. Um único passo, sem precisar de nada do Caminho A.

Os dois caminhos terminam no mesmo sítio: **controlo total e persistente** de `ribeira.test`. O F-05 (captura de credenciais na rede) é um vetor lateral que, sozinho, foi contido por outras camadas de defesa, mas que reforça qualquer um dos caminhos quando essas camadas falham.

# Achados detalhados

## F-01 · Modelo de certificado AD CS permite forjar identidades (ESC1)

| | |
| --- | --- |
| **Gravidade** | Crítica |
| **CVSS** | CVSS 3.1 = 9.9 — `AV:N/AC:L/PR:L/UI:N/S:C/C:H/I:H/A:H` |
| **Técnica ATT&CK** | T1649 Steal or Forge Authentication Certificates |
| **Sistemas afetados** | DC01 (autoridade de certificação `Ribeira-CA`) |

**Descrição.** O modelo de certificado `RibeiraVPN`, publicado na autoridade de certificação do domínio, tinha ativa a opção *Enrollee Supplies Subject* — o requerente escolhe o nome (identidade) que vai no certificado. Combinada com autenticação de cliente, inscrição aberta a qualquer utilizador do domínio e sem aprovação de gestor, esta opção corresponde ao padrão de abuso **ESC1**: qualquer utilizador pode pedir um certificado "em nome de" outra conta, incluindo o Administrator.

**Impacto.** Um certificado é prova de identidade no domínio. Um utilizador comum pode obter um certificado que o AD aceita como sendo o Administrator e, com ele, tomar o controlo do domínio — sem conhecer nenhuma palavra-passe privilegiada. É o caminho mais curto e mais silencioso até ao comprometimento total.

**Como reproduzir.**

1. Enumerar os modelos vulneráveis (a partir do Kali, como `ana.teste`):
   `certipy-ad find -vulnerable -stdout` → o `RibeiraVPN` aparece marcado `ESC1`.
2. Pedir um certificado com o UPN do Administrator, indicando o SID do domínio (para contornar a mitigação KB5014754):
   `certipy-ad req ... -upn 'administrator@ribeira.test' -sid 'S-1-5-21-...-500'` → `administrator.pfx`.
3. Autenticar com o certificado e obter o bilhete e o *hash* do Administrator:
   `certipy-ad auth -pfx administrator.pfx` → *Got TGT / Got hash*; confirmado com `nxc smb ... (Pwn3d!)`.

**Evidência.** `attack/evidence/AT-04/` (`01-find.txt`, `02-exploit.txt`). Nota técnica: um DC atualizado (patch KB5014754 de 2022) recusa o primeiro pedido com `KDC_ERROR_CLIENT_NOT_TRUSTED` porque o certificado não carrega o SID; o atacante contorna-o indicando o SID do Administrator. A mitigação ajuda mas não substitui corrigir o modelo.

**Como se deteta.** Eventos **4886** (pedido de certificado) e **4887** (certificado emitido) em que quem pede (`ana.teste`) difere de quem o certificado identifica (`administrator`). Regra Sigma: `detections/sigma/adcs_esc1_pedido.yml` (testada; `make check` 8/8).

**Recomendação.**

1. Desligar o *Enrollee Supplies Subject* — o nome do certificado passa a ser construído a partir do AD (prioridade imediata; feito e provado neste teste).
2. Exigir **aprovação de gestor** (*CA certificate manager approval*) para a emissão.
3. Limitar a inscrição a um grupo específico (ex.: `VPN-Users`), em vez de a todos os utilizadores do domínio.
4. Rever os restantes vetores de AD CS (ESC2–ESC8) com o `certipy find`.

**Re-teste.** Com o *Enrollee Supplies Subject* desligado (`msPKI-Certificate-Name-Flag` sem o bit `0x1`), o `certipy find -vulnerable` deixou de encontrar **qualquer** modelo vulnerável — a própria ferramenta do atacante confirma que o ESC1 fechou. Evidência: `hardening/H-03-adcs-esc1.md` e `hardening/evidence/H-03/`.

**Referências.** MITRE ATT&CK T1649; Microsoft KB5014754; SpecterOps, *Certified Pre-Owned*.

## F-02 · Conta de serviço com palavra-passe fraca e cifra RC4 (Kerberoasting)

| | |
| --- | --- |
| **Gravidade** | Alta |
| **CVSS** | CVSS 3.1 = 8.8 — `AV:N/AC:L/PR:L/UI:N/S:U/C:H/I:H/A:H` |
| **Técnica ATT&CK** | T1558.003 Kerberoasting |
| **Sistemas afetados** | Domínio (conta `svc-backup`) |

**Descrição.** A conta de serviço `svc-backup` tinha um SPN registado, uma palavra-passe fraca (um padrão "estação + ano") e aceitava a cifra fraca **RC4**. No Kerberos, qualquer utilizador autenticado pode pedir um bilhete de serviço para um SPN; esse bilhete vem cifrado com a *hash* da palavra-passe da conta de serviço e pode ser partido offline.

**Impacto.** Um utilizador comum obtém as credenciais da conta de serviço sem a tocar e sem gerar ruído. No caso da Ribeira, a `svc-backup` é membro do `Suporte-TI`, o que abre diretamente o F-03 (abuso de ACL) e, por aí, a cadeia até ao domínio.

**Como reproduzir.**

1. Pedir o bilhete (a partir do Kali, como `ana.teste`):
   `impacket-GetUserSPNs -dc-ip 192.168.64.10 -request -outputfile h.hash ribeira.test/ana.teste`.
2. Partir offline com uma lista dirigida: a `rockyou` (14 M) não parte, mas uma lista de padrões (estação/empresa/ano, ~288 candidatos) parte em menos de um segundo.

**Evidência.** `attack/evidence/AT-02/`. Lição: o comprimento não chega — uma palavra-passe *previsível* cai a um ataque dirigido de centenas de tentativas mesmo resistindo a 14 milhões de palavras-passe reais.

**Como se deteta.** Evento **4769** (pedido de bilhete de serviço) com `TicketEncryptionType 0x17` (RC4). Regra Sigma: `detections/sigma/kerberoasting_rc4.yml`.

**Recomendação.**

1. Palavra-passe longa e aleatória (25+ caracteres) ou, melhor, migrar para uma **gMSA** (conta de serviço gerida pelo AD, que roda a palavra-passe sozinha).
2. Forçar **AES** e desativar o **RC4** na conta (feito e provado neste teste).
3. Privilégios mínimos para a conta (ver F-03).

**Re-teste.** Depois de forçar AES (`msDS-SupportedEncryptionTypes = 24`) e de pôr uma palavra-passe aleatória de 44 caracteres, o bilhete passou a vir em **AES256** e as mesmas 820 candidatas que antes partiam a palavra-passe não recuperaram nada (`hashcat`, `Exhausted`, 0/820). Evidência: `hardening/H-01-kerberoasting.md`.

**Referências.** MITRE ATT&CK T1558.003.

## F-03 · Grupo de suporte pode repor a palavra-passe de um administrador (abuso de ACL)

| | |
| --- | --- |
| **Gravidade** | Alta |
| **CVSS** | CVSS 3.1 = 8.8 — `AV:N/AC:L/PR:L/UI:N/S:U/C:H/I:H/A:H` |
| **Técnica ATT&CK** | T1098 Account Manipulation |
| **Sistemas afetados** | Domínio (conta `adm.ti`, grupo `Suporte-TI`) |

**Descrição.** O grupo `Suporte-TI` tinha, sobre a conta de administração `adm.ti`, o direito estendido **ForceChangePassword** — repor a palavra-passe sem conhecer a anterior. Era uma permissão "para o suporte ajudar a redefinir passwords" que nunca foi retirada e que se estendia a uma conta privilegiada.

**Impacto.** Quem controlar qualquer membro do `Suporte-TI` (por exemplo a `svc-backup`, do F-02) pode definir uma palavra-passe nova para a `adm.ti` e entrar como ela — uma escalada de privilégios silenciosa.

**Como reproduzir.** Autenticado como `svc-backup`: `net rpc password "adm.ti" ... -U 'ribeira.test/svc-backup' -S dc01.ribeira.test` → sucesso; login confirmado como `adm.ti`.

**Evidência.** `attack/evidence/AT-03/`.

**Como se deteta.** Evento **4724** (reposição de palavra-passe) em que o alvo é privilegiado e o autor não é o helpdesk autorizado. Regra Sigma: `detections/sigma/acl_alteracao_perigosa.yml`.

**Recomendação.**

1. Remover o direito `ForceChangePassword` do `Suporte-TI` sobre contas privilegiadas (feito e provado neste teste).
2. Rever **todas** as ACLs do domínio com o **BloodHound** (`ForceChangePassword`, `GenericAll`, `WriteDacl`...).
3. Modelo de camadas: contas de administração nunca geridas por grupos de suporte de utilizadores; reposições privilegiadas por um fluxo com aprovação.

**Re-teste.** Com o direito removido, a mesma reposição — mesmo com a `svc-backup` controlada — passou a devolver **`NT_STATUS_ACCESS_DENIED`**. Evidência: `hardening/H-02-abuso-acl.md`.

**Referências.** MITRE ATT&CK T1098.

## F-04 · Estação de trabalho de confiança para delegação (unconstrained)

| | |
| --- | --- |
| **Gravidade** | Alta |
| **CVSS** | CVSS 3.1 = 8.0 — `AV:N/AC:H/PR:H/UI:N/S:C/C:H/I:H/A:H` |
| **Técnica ATT&CK** | T1187 Forced Authentication · T1558 · T1003.006 DCSync |
| **Sistemas afetados** | WS01, DC01, domínio |

**Descrição.** O computador WS01 — uma estação — estava marcado como "de confiança para delegação" (*unconstrained*), uma propriedade que só os controladores de domínio deviam ter. Com ela, quando qualquer conta se autentica por Kerberos no WS01, o WS01 guarda em memória o bilhete (TGT) dessa conta.

**Impacto.** Um atacante com acesso de administrador ao WS01 (obtido pela cadeia F-02 → F-03) obriga o controlador de domínio a autenticar-se no WS01, captura o bilhete do `DC01$` e, com ele, replica a base de dados de credenciais do domínio (DCSync), extraindo a chave-mestra **`krbtgt`**. A partir daí forjam-se *Golden Tickets*: acesso a qualquer identidade, que sobrevive a mudanças de palavra-passe. É o **compromisso total e persistente** do domínio.

**Como reproduzir.** Enumerar a delegação (`impacket-findDelegation` → `WS01$` Unconstrained); com o Rubeus a correr como SYSTEM no WS01, coagir o DC (`nxc coerce_plus`, DFSCoerce/PetitPotam); capturar o TGT do `DC01$` (flag `forwarded`); converter e fazer DCSync (`impacket-secretsdump -just-dc-user krbtgt`). Pré-requisito de rede: a firewall do WS01 tem de aceitar a ligação do DC.

**Evidência.** `attack/evidence/AT-06/`. O diagnóstico mais instrutivo: a ausência de um evento **4624** do `DC01$` no WS01 revelou que a firewall bloqueava a ligação — a mensagem "Exploit Success" da coação não garante que a autenticação aterrou.

**Como se deteta.** Evento **4624** (tipo 3, Kerberos) de um `DC01$` numa estação (um DC a ligar-se a um posto é anómalo); e a **replicação pedida fora do padrão** (DCSync). Regra Sigma: `detections/sigma/delegacao_sem_restricoes.yml`.

**Recomendação.**

1. Remover a delegação sem restrições do WS01 (feito e provado neste teste); usar delegação restrita (constrained/RBCD) só onde for mesmo necessária.
2. Pôr os DCs e as contas privilegiadas no grupo **Protected Users** e marcar as contas sensíveis como "não pode ser delegada".
3. Aplicar o modelo de camadas e o **LAPS**, e deixar de pôr grupos de TI como administradores locais das estações — foi esse elo que ligou o F-03 ao F-04.

**Re-teste.** Com a marca removida (`TrustedForDelegation = False`), a enumeração do atacante (`impacket-findDelegation`) deixou de encontrar o `WS01$` — só mostra o `DC01$`, o que é normal num DC. Sem a marca, o DC já não entrega um bilhete reutilizável ao WS01, pelo que não há nada para capturar. Evidência: `hardening/H-05-delegacao.md`.

**Referências.** MITRE ATT&CK T1187, T1003.006.

## F-05 · Protocolos de resolução de nomes legados e NTLMv1 ativos

| | |
| --- | --- |
| **Gravidade** | Média |
| **CVSS** | CVSS 3.1 = 6.4 — `AV:A/AC:H/PR:N/UI:R/S:U/C:H/I:H/A:N` |
| **Técnica ATT&CK** | T1557.001 Adversary-in-the-Middle: LLMNR/NBT-NS Poisoning |
| **Sistemas afetados** | WS01 (e, por omissão, qualquer Windows do domínio) |

**Descrição.** O WS01 tinha ativos os protocolos de resolução de nomes por difusão **LLMNR**, **NBT-NS** e **MDNS** — que não têm autenticação — e permitia o **NTLMv1**. Quando o Windows não resolve um nome por DNS, pergunta à rede local "quem é este nome?"; qualquer máquina pode responder "sou eu".

**Impacto.** Um atacante na mesma rede captura credenciais de um utilizador do domínio só por este escrever mal um nome (ex.: `\\srvfiles`). No teste, a captura **funcionou sempre**, mas o aproveitamento foi contido por três camadas independentes: o Windows 11 moderno já não envia NTLMv1, a palavra-passe da vítima resistiu offline, e a assinatura SMB do DC bloqueou o *relay*. **Não se deve depender dessas camadas** — basta uma conta fraca, um Windows antigo ou SMB sem assinatura para a mesma captura virar comprometimento.

**Como reproduzir.** Responder à escuta no Kali (`sudo responder -I eth0`); na estação, abrir um nome inexistente sem pontos (`\\srvfiles`); o Responder envenena e captura o *hash* do utilizador.

**Evidência.** `attack/evidence/AT-05/`.

**Como se deteta.** **Ponto cego assumido.** A captura é um ataque de rede, sem evento limpo do lado do Windows — por isso **não há regra de deteção** e a defesa é **preventiva**. Onde houver monitorização de rede, o sinal é um host a responder a nomes que não lhe pertencem.

**Recomendação.**

1. Desligar LLMNR, NBT-NS e MDNS, e impor só NTLMv2 (`LmCompatibilityLevel=5`) — por **GPO em todo o domínio** (feito e provado no WS01 neste teste; falta generalizar).
2. Manter a assinatura SMB obrigatória.

**Re-teste.** Este achado deu a lição mais importante do teste sobre metodologia. A primeira correção (LLMNR + NBT-NS + NTLMv1) passava na verificação de configuração — o registo dizia "desligado" — mas o **re-teste comportamental com o Responder revelou duas falhas que a configuração escondia**: o NBT-NS só desliga depois de reiniciar a máquina, e o MDNS nunca tinha sido coberto. Depois de reforçar a correção (incluir o MDNS) e reiniciar, o Responder ficou **em silêncio total**. É a prova prática de que uma correção sem re-teste é só uma opinião. Evidência: `hardening/H-04-llmnr-ntlmv1.md`.

**Referências.** MITRE ATT&CK T1557.001.

# Conclusão e próximos passos

**O que fica resolvido.** Os cinco achados foram corrigidos e cada correção foi provada repetindo o ataque: o ESC1 deixou de ser explorável, a conta de serviço ficou resistente, a reposição de palavra-passe privilegiada passou a ser recusada, a estação deixou de ser alvo de delegação, e os protocolos de nomes ficaram mudos. Os dois caminhos independentes até ao domínio estão fechados.

**O que fica por resolver (recomendado a seguir).** As correções foram aplicadas às máquinas do laboratório; em produção devem ser generalizadas e reforçadas:

- **Causa-raiz, não só sintomas:** a cadeia só existe porque não há separação por camadas. Introduzir *tiering*, **Protected Users**, **LAPS** e tirar os grupos de TI de administradores locais dos postos fecha vários achados de uma vez.
- **Generalizar por GPO:** as correções de protocolos de nomes (F-05) e de cifras devem ir por política de grupo a todas as máquinas, não uma a uma.
- **Rever o que não foi tocado:** passar o BloodHound a todas as ACLs (F-03) e o `certipy` a todos os modelos de certificado (F-01).
- **Vigiar:** as quatro regras de deteção escritas neste teste cobrem o Kerberoasting, o abuso de ACL, o ESC1 e a delegação; recomenda-se integrá-las num SIEM com recolha contínua de eventos.

**Avaliação global.** Com a conta de um único funcionário, o domínio caía por dois caminhos independentes, um deles num só passo. É um risco **crítico**. Depois das correções provadas, e aplicando a defesa em profundidade recomendada, o mesmo atacante fica sem caminho conhecido até ao domínio.

# Apêndice A: ferramentas

| Ferramenta | Versão | Para quê |
| --- | --- | --- |
| Ansible | (core 2.x) | Montar e configurar o laboratório, aplicar e corrigir as falhas |
| Impacket | 0.14.0.dev0 | GetUserSPNs, findDelegation, getTGT, ticketConverter, secretsdump |
| NetExec (nxc) | — | Enumeração SMB/LDAP e coação (coerce_plus) |
| Certipy-ad | 5.1.0 | Enumeração e exploração de AD CS (ESC1) |
| Rubeus | — | Captura de bilhetes Kerberos no WS01 (delegação) |
| hashcat | 7.1.2 | Quebra offline de bilhetes Kerberos (modos 13100/19700) |
| John the Ripper | (jumbo) | Quebra offline (apoio) |
| Responder | 3.2.2.0 | Envenenamento LLMNR/NBT-NS/MDNS e captura de credenciais |
| Chainsaw | 2.18.0 | Validação das regras Sigma contra eventos reais (deteção) |
| BloodHound CE | — | Reconhecimento de caminhos de ataque no AD |

# Apêndice B: cronologia

| Data e hora (UTC) | Evento |
| --- | --- |
| 2026-11-29 ~13:50 | AT-01 Reconhecimento (enumeração de utilizadores, grupos e SPNs) |
| 2026-11-29 13:56 | AT-02 Kerberoasting da `svc-backup` |
| 2026-11-29 14:12 | AT-03 Abuso de ACL — tomada da `adm.ti` |
| 2026-11-29 14:21 | AT-04 AD CS ESC1 — certificado de Administrator (Domain Admin) |
| 2026-11-29 15:02 | AT-05 LLMNR/NBT-NS — captura de credenciais |
| 2026-11-29 19:10–19:18 | AT-06 Delegação → DCSync da `krbtgt` (compromisso total) |
| 2026-12-03 | Correção e prova de F-02 (Kerberoasting) e F-03 (ACL) |
| 2026-12-04 | Correção e prova de F-01 (ESC1), F-05 (protocolos) e F-04 (delegação) |
| 2026-12-05 | Relatório |

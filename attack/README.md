# Cadeia de ataque

Aqui documentas, passo a passo, o caminho do atacante: do utilizador normal no WS01 até ao controlo do domínio. Cada passo é **um ficheiro** feito a partir de [`_template.md`](_template.md), com a técnica MITRE ATT&CK, o que fizeste, a evidência e o que o defensor vê.

> **Só no laboratório.** Em Portugal, aceder a sistemas informáticos sem autorização é crime (Lei do Cibercrime, Lei n.º 109/2009, artigo 6.º). Mantém-te dentro do âmbito definido em [`../docs/scenario.md`](../docs/scenario.md).

## Como trabalhar cada passo

1. Escolhe uma vulnerabilidade do [registo](../docs/vulnerability-register.md) e faz uma cópia limpa das máquinas.
2. Faz o passo e escreve o ficheiro `AT-NN-nome.md` **enquanto o fazes**: o que tentaste, o que falhou, o que funcionou.
3. Guarda a evidência em `attack/evidence/AT-NN/` (o Git ignora as pastas vazias; põe lá pelo menos um `.gitkeep` se ficar vazia).
4. Anota o que o defensor viu (eventos) e passa para a deteção em [`../detections/`](../detections/README.md).

## A cadeia

Do utilizador sem privilégios (`ana.teste`) até ao controlo do domínio `ribeira.test`:

| Passo | Técnica ATT&CK | Origem → destino | Vuln. | Estado |
| --- | --- | --- | --- | --- |
| [AT-01](AT-01-reconhecimento.md) · Reconhecimento | T1018 · T1087.002 · T1069.002 | KALI → DC01 | — | **Feito** |
| [AT-02](AT-02-kerberoasting.md) · Kerberoasting (svc-backup) | T1558.003 | KALI → DC01 | VULN-001 | **Feito** |
| [AT-03](AT-03-abuso-acl.md) · Abuso de ACL (adm.ti) | T1098 | KALI → DC01 | VULN-002 | **Feito** |
| [AT-04](AT-04-adcs-esc1.md) · AD CS ESC1 (cert de Administrator) | T1649 | KALI → DC01 | VULN-003 | **Feito** |
| [AT-05](AT-05-llmnr-ntlmv1.md) · LLMNR/NTLMv1 (captura) | T1557.001 | KALI ↔ WS01 | VULN-004 | **Feito** |
| [AT-06](AT-06-delegacao-dcsync.md) · Delegação → DCSync (domínio) | T1187 · T1558 · T1003.006 | KALI → WS01 → DC01 | VULN-005 | **Feito** |

Estados: **Por fazer**, **Feito**, **Detetado**, **Corrigido**, **Provado**.

## Dicas

- O valor do projeto está nas **tuas explicações**: porque funciona, o que o defensor vê e como se corrige. Um comando sem explicação não diz nada a quem lê.
- Uma tentativa que falhou, bem explicada, vale tanto como uma que funcionou.
- Nunca ponhas palavras-passe, chaves ou ficheiros de terceiros no repositório.

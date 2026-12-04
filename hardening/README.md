# Correção e prova

Fechar o ciclo: para cada vulnerabilidade que atacaste e detetaste, corriges e **provas** que a correção funciona, repetindo o mesmo ataque. Uma correção sem re-teste é só uma opinião.

## Uma ficha por correção

Cria um ficheiro `H-NN-nome.md` por correção, a partir deste modelo:

```markdown
# H-01 · Título curto

| | |
| --- | --- |
| **Vulnerabilidade** | VULN-000 |
| **Passo de ataque** | attack/AT-01-nome.md |
| **Gravidade antes** | CVSS (versão e vetor) = 0.0 |
| **Gravidade depois** | CVSS (versão e vetor) = 0.0 |

## O que mudou
Descrição da correção e onde está no código (ficheiro do Ansible e variável, por exemplo
`ribeira_weak_vuln_000: false`).

## Re-teste
Repete o passo do ataque nas mesmas condições (cópia limpa, mesmo ponto de partida).
Antes: o que aconteceu. Depois: o que aconteceu. Evidência em `hardening/evidence/H-01/`.

## Deteção
A regra Sigma continua a disparar na tentativa que a correção bloqueou? (Convém que sim.)

## Risco que fica
O que a correção não resolve e o que se recomenda a seguir.
```

## Como se faz o "antes e depois"

1. Com a vulnerabilidade ativa (`ribeira_weak_<id>: true`), faz o ataque e guarda a evidência.
2. Muda a variável para `false` e corre `ansible-playbook site.yml --tags misconfigurations`.
3. Repete o ataque exatamente da mesma forma e guarda a evidência.
4. Compara. Se o ataque ainda funciona, a correção não chegou: volta ao passo 2.

## Tabela de correções

| Ficha | Vulnerabilidade | Gravidade antes → depois | Re-teste | Estado |
| --- | --- | --- | --- | --- |
| [H-01](H-01-kerberoasting.md) | VULN-001 Kerberoasting (svc-backup) | 8.8 Alta → 3.1 Baixa | passou (ataque falha: AES + 0/820 partidas) | Provada |
| [H-02](H-02-abuso-acl.md) | VULN-002 Abuso de ACL (Suporte-TI → adm.ti) | 8.8 Alta → vetor eliminado (resíduo Baixo) | passou (ataque falha: Access Denied) | Provada |
| [H-03](H-03-adcs-esc1.md) | VULN-003 AD CS ESC1 (modelo RibeiraVPN) | 9.9 Crítica → vetor eliminado (resíduo Baixo) | passou (certipy: 0 modelos vulneráveis) | Provada |
| [H-04](H-04-llmnr-ntlmv1.md) | VULN-004 LLMNR/NBT-NS/MDNS + NTLMv1 (WS01) | 6.4 Média → vetor eliminado (resíduo Baixo) | passou (Responder em silêncio) | Provada |
| [H-05](H-05-delegacao.md) | VULN-005 Delegação sem restrições (WS01) | 8.0 Alta → vetor eliminado (resíduo Baixo) | passou (findDelegation: WS01 desaparece) | Provada |

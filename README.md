<p align="center"><img src="docs/imagens/logo.svg" width="96" alt=""></p>

<h1 align="center">xiaofang-free</h1>

<p align="center">Firmware livre para a câmera XiaoFang de primeira geração. Roda do cartão microSD, sem a nuvem, com RTSP e uma página de ajustes nova.</p>

<p align="center"><a href="../../releases/latest"><b>Baixar a versão mais recente</b></a>&nbsp;&nbsp;&nbsp;<a href="LEIA-ME.md">Guia de instalação</a>&nbsp;&nbsp;&nbsp;<a href="README.en.md">English</a></p>

![Página da câmera: Estado](docs/imagens/status.png)

## O que faz

- Vídeo RTSP com usuário e senha: `rtsp://<endereço>/high` (1920x1080) e `/low` (960x540 ou 480x270), com áudio.
- Página por HTTPS, com certificado da própria câmera para instalar no computador e no celular.
- Página própria com login: imagem, visão noturna, luzes, Wi-Fi, rede fixa ou DHCP, proxy, fuso e servidor de hora.
- Aviso de movimento pelo detector do chip, para um ntfy na rede de casa e para um webhook do Home Assistant.
- Gravação no cartão em MP4 de 5 minutos: sempre, por horário ou com movimento, com dias a manter e espaço livre escolhidos na página.
- Funciona com Frigate, Home Assistant e outros gravadores pelo RTSP, junto com a gravação no cartão.
- Atualização pela página com o arquivo `.tar` da release.
- Página em português e inglês, com a escolha em Sistema.
- SSH opcional, desligado de fábrica.
- Não grava nada na memória da câmera: sem o cartão, ela volta ao normal.

## Para qual câmera serve

Só a XiaoFang de primeira geração (iSC5, caixinha quadrada branca), com firmware 3.0.3.56 ou anterior. A XiaoFang 1S, quase igual por fora, não serve.

Com firmware mais novo, a câmera não roda o cartão: volte antes para o 3.0.3.56. O link para baixar e o passo a passo estão em [Voltar o firmware](LEIA-ME.md#voltar-o-firmware-para-o-303056).

## Instalar

1. Use um cartão microSD de até 32 GB, formatado em FAT32, com uma partição só.
2. Baixe o `xiaofang-free-X.Y.Z.zip` da [release mais recente](../../releases/latest) e copie o conteúdo para a raiz do cartão.
3. Preencha o `wifi.txt` com o nome e a senha da rede de 2,4 GHz. Em `IP=`, opcional, ponha o endereço que a câmera deve usar (por exemplo `192.168.1.50`): assim você já sabe onde abrir a página. Vazio, o roteador escolhe.
4. Ponha o cartão na câmera e ligue. Com a luz azul fixa, abra `http://<endereço>` e crie o usuário e a senha.

O passo a passo completo, com as luzes, a volta do firmware e os problemas comuns, está no [LEIA-ME](LEIA-ME.md). Para NVR e Frigate, veja [docs/NVR-E-FRIGATE.md](docs/NVR-E-FRIGATE.md).

## Telas

| Imagem | Wi-Fi | Sistema |
|---|---|---|
| ![Imagem](docs/imagens/imagem.png) | ![Wi-Fi](docs/imagens/wifi.png) | ![Sistema](docs/imagens/sistema.png) |

| Movimento | Gravação |
|---|---|
| ![Movimento](docs/imagens/movimento.png) | ![Gravação](docs/imagens/gravacao.png) |

<p align="center"><img src="docs/imagens/status-celular.png" width="260" alt="Página da câmera no celular"></p>

## Segurança

O Linux da câmera é antigo e não dá para trocar. Ponha a câmera numa rede separada, bloqueie a saída dela para a internet e nunca abra porta da câmera para fora. Para relatar uma falha, veja [SECURITY.md](SECURITY.md).

## Montar a partir do código

No Linux (ou no WSL), com o compilador ARM da Bootlin (armv5-eabi, uClibc):

```
bash tools/build.sh
```

O zip e o tar saem em `dist/`.

## Licença

MIT. Este projeto não é ligado à Xiaomi, e o firmware original dela não está aqui.

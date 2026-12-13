# Usar a câmera num NVR ou no Frigate

O que a câmera entrega, conferido no código do servidor de vídeo (`src/video.c`):

| Item | Valor |
|---|---|
| Endereços | `rtsp://USUÁRIO:SENHA@IP/high` (1920x1080) e `rtsp://USUÁRIO:SENHA@IP/low` (960x540, ou o tamanho escolhido em Vídeo) |
| Porta | 554 |
| Senha | A mesma da página, por Digest. Não há acesso sem senha |
| Transporte | RTP por TCP. Por UDP a câmera recusa (erro 461) |
| Vídeo | H.264, 30 quadros por segundo, quadro-chave a cada segundo |
| Áudio | G.711 A-law (PCMA), 8 kHz, mono |
| Conexões ao mesmo tempo | Até 8 |
| ONVIF, foto avulsa (JPEG) | Não tem |
| Movimento | Aviso por ntfy na rede de casa (página, Movimento). O NVR não recebe esse evento |

## O que o NVR precisa aceitar

- RTSP genérico, com usuário e senha.
- RTSP por TCP. No ffmpeg, `-rtsp_transport tcp`.
- Para gravar com som em MP4: converter o PCMA para AAC. Sem som, nada a converter.

Servem, por exemplo: Frigate, go2rtc, Blue Iris, Agent DVR, Shinobi, ZoneMinder, Synology Surveillance Station e
NVRs que aceitam "câmera RTSP genérica". NVR que só aceita câmeras por ONVIF não serve.

## Frigate

Use o fluxo leve para a detecção e o principal para gravar. Com o go2rtc que vem no Frigate, a câmera recebe uma
conexão só por fluxo, mesmo com o Frigate e outros aparelhos assistindo.

```yaml
go2rtc:
  streams:
    xiaofang: rtsp://USUÁRIO:SENHA@192.168.1.50/high
    xiaofang_leve: rtsp://USUÁRIO:SENHA@192.168.1.50/low

cameras:
  xiaofang:
    ffmpeg:
      output_args:
        record: preset-record-generic-audio-aac   # PCMA vira AAC na gravação
      inputs:
        - path: rtsp://127.0.0.1:8554/xiaofang
          input_args: preset-rtsp-restream
          roles: [record]
        - path: rtsp://127.0.0.1:8554/xiaofang_leve
          input_args: preset-rtsp-restream
          roles: [detect]
    detect:
      width: 960
      height: 540
      fps: 5
```

## Ver no navegador

O navegador não toca RTSP. Um programa num computador da casa lê o RTSP da câmera e entrega o vídeo num formato que o navegador toca, com som e quase sem atraso. Nada muda na câmera.

Com o [go2rtc](https://github.com/AlexxIT/go2rtc), no `go2rtc.yaml`:

```yaml
streams:
  xiaofang: rtsp://USUÁRIO:SENHA@192.168.1.50/high
```

Abra `http://<computador>:1984/stream.html?src=xiaofang` em qualquer navegador da rede. O Frigate e o Home Assistant já trazem o go2rtc: a câmera configurada neles aparece ao vivo na própria página.

Fora de casa, use uma VPN (por exemplo, Tailscale ou WireGuard). Nunca abra porta da câmera nem do go2rtc no roteador.

## Cuidados

- A câmera usa Wi-Fi de 2,4 GHz. Gravar o fluxo principal o dia todo pede sinal bom (acima de 60% em Estado).
- O fluxo principal usa cerca de 2,4 Mbit/s, e o leve, cerca de 0,7 Mbit/s. A qualidade se ajusta sozinha quando há
  muito movimento.
- Cliente lento (Wi-Fi fraco) pula quadros até o próximo quadro-chave, sem travar os outros.
- O aviso de movimento da câmera vai só para o ntfy. Para gravar por movimento, o NVR detecta pelo vídeo.
- No VLC, o atraso padrão é de 1 segundo de espera. Para ver mais perto do tempo real: **Ferramentas, Preferências,
  Entrada/Codecs, Cache da rede** em 300 ms.

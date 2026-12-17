# xiaofang-free: instalação

Firmware livre para a câmera XiaoFang de primeira geração. Roda do cartão de memória e não grava nada na memória da câmera: sem o cartão, ela volta ao normal.

## O que precisa

- XiaoFang de primeira geração (iSC5, caixinha quadrada branca). A XiaoFang 1S, quase igual por fora, não serve.
- Firmware da câmera 3.0.3.56 ou anterior. Os mais novos não rodam o cartão (veja "Voltar o firmware").
- Cartão microSD de até 32 GB.
- Rede Wi-Fi de 2,4 GHz, aberta ou com WPA.
- Um computador para preparar o cartão.

## Instalar do zero

1. **Desligue a câmera** (tire da tomada) e tire o cartão.
2. **Use um cartão formatado em FAT32, com uma partição só.**
3. **Baixe** o `xiaofang-free-X.Y.Z.zip` da release mais recente e confira, se quiser, o código no `SHA256SUMS`:
   ```
   Get-FileHash $HOME\Downloads\xiaofang-free-X.Y.Z.zip
   ```
4. **Extraia o zip e copie o que está dentro para a raiz do cartão.** O "Extrair tudo" do Windows cria uma pasta
   com o nome do zip: o que vai para o cartão é o conteúdo dela. Na raiz devem ficar só o `snx_autorun.sh`, o
   `wifi.txt` e a pasta `xiaofang`.
5. **Configure o Wi-Fi:** abra o `wifi.txt` do cartão no Bloco de Notas e complete:
   ```
   SSID=nome da rede
   PASSWORD=senha da rede
   IP=
   ```
   A senha tem de 8 a 63 caracteres (vazia se a rede for aberta). O nome e a senha não podem ter `"` nem `\`.
   `IP=` é opcional: vazio, o roteador dá o endereço; com um endereço (por exemplo `IP=192.168.1.50`), a câmera usa
   esse, com o gateway e o DNS no `.1` da mesma rede. Depois, o endereço e a rede mudam pela página (Wi-Fi, Rede).
   Salve. Depois de lido, o `wifi.txt` some do cartão.
6. **Ejete o cartão** pelo Windows, coloque na câmera desligada e ligue na tomada.
7. **Acompanhe a luz:**

   | Luz | Quer dizer |
   |---|---|
   | Laranja fixo, nos primeiros segundos | A câmera está ligando |
   | Laranja piscando | O xiaofang-free está começando |
   | Azul piscando | Conectando ao Wi-Fi |
   | Azul fixo | Conectada. Em geral, menos de 1 minuto depois de ligar |
   | Laranja fixo, depois de piscar | Não conectou: falta o `wifi.txt` ou o nome e a senha estão errados |

8. **Ache o endereço da câmera:** depois do azul fixo, ela grava o `endereco.txt` na raiz do cartão. Tire a câmera
   da tomada, leia o arquivo no computador e ponha o cartão de volta. Ou veja na lista de aparelhos do roteador.
   Abra `http://<endereço>` no navegador.
9. **No primeiro acesso, crie o usuário e a senha.** Eles abrem a página e o vídeo.
   Com a senha criada, a câmera oferece o **HTTPS**, que cifra a conexão. Na primeira vez o navegador avisa "Não seguro", porque o
   certificado é da própria câmera: escolha Avançado e continue, ou instale o certificado (Sistema, Certificado HTTPS).
   Sem HTTPS, quem estiver na mesma rede pode ler o que passa. Dá para trocar depois em **Sistema**, **HTTPS**.

## Atualizar

Em **Sistema**, **Atualizar**, **Escolher arquivo**, escolha o `xiaofang-free-X.Y.Z.tar` da versão nova. A câmera
confere o pacote, instala e reinicia. Os ajustes, a senha e o Wi-Fi continuam. O número da versão aparece em Sistema
e no fim do menu.

## Idioma

A página segue o idioma do navegador (português ou inglês). Para escolher, vá em **Sistema**, **Idioma**.

## Voltar o firmware para o 3.0.3.56

Só se a luz não sair do laranja da câmera e a página não abrir: o firmware é novo demais. **É o passo de risco:**
se a energia cair no meio, a câmera pode não ligar mais.

1. Baixe o firmware 3.0.3.56 (`firmware-3.0.3.56_upd_isa.camera.isc5.bin.extracted.7z`): https://mega.nz/file/pTASRYIZ#Jh-3UW9UTJEnebLN5MfTJof-2Q5OyvaKPqdatvk6YeM
   Confira o código antes de usar. Se for diferente, não use:
   ```
   Get-FileHash $HOME\Downloads\firmware-3.0.3.56_upd_isa.camera.isc5.bin.extracted.7z
   ```
   Tem que dar `5C309884FD92A8FC2D532601AA9F89F8C3BCDB120AA476F783B9B21371C2120F`. O Windows 11 abre o `.7z`
   (botão direito, **Extrair tudo**); nos anteriores, use o 7-Zip.
2. Use um cartão formatado em FAT32, com uma partição só.
3. No Explorador, ligue **Exibir**, **Mostrar**, **Extensões de nomes de arquivos**. Sem isso, o arquivo renomeado
   vira `FIRMWARE_660R.bin.elf` sem você ver.
4. Extraia e copie para a raiz do cartão os arquivos soltos, sem a pasta. Renomeie o `0.elf` para
   `FIRMWARE_660R.bin`.
5. Com a câmera fora da tomada, ponha o cartão. Segure o botão **SETUP**, ligue na tomada e continue segurando
   por uns 15 segundos.
6. A luz fica amarela fixa e depois alterna entre amarelo e azul. **Não tire da tomada.** A câmera reinicia sozinha.
   Se passar de 5 minutos sem reiniciar, tire e ligue de novo.
7. Pronto. Volte ao "Instalar do zero". Não aceite atualização de firmware pelo app da Xiaomi: ela desfaz isto.

## Vídeo

Na página, em Estado, estão os dois endereços para copiar:

- `rtsp://<endereço>/high`: 1920x1080
- `rtsp://<endereço>/low`: 960x540 ou 480x270

Use o mesmo usuário e senha da página (VLC, Frigate, LoganOS e outros).

## Aviso de movimento

Em **Movimento**, ligue **Detectar movimento**, escolha a sensibilidade e ponha em **Enviar para** o endereço de um
tópico do [ntfy](https://ntfy.sh) na rede de casa, por exemplo `http://192.168.1.3/camera`. A câmera não tem HTTPS:
o ntfy.sh na internet não funciona daqui, só um ntfy instalado num computador da casa. Depois de um aviso, ela espera
1 minuto antes do próximo. **Aviso de teste** manda um aviso na hora.

Para o Home Assistant, crie uma automação com o gatilho **Webhook**, marque o método GET e ponha o endereço dela em
**Home Assistant**, por exemplo `http://192.168.1.3:8123/api/webhook/camera-sala`. Os dois avisos podem ficar ligados
juntos. Para gravar no servidor (Frigate e outros NVR), veja `docs/NVR-E-FRIGATE.md`: eles puxam o vídeo da câmera e
funcionam junto com a gravação no cartão.

## Gravação no cartão

Em **Gravação**, escolha quando gravar: **Sempre**, **Por horário** (das X às Y, também cruzando a meia-noite) ou
**Com movimento** (até 30 segundos depois do último). **Qualidade** Alta grava em 1920x1080, Baixa na resolução do
vídeo leve. A câmera grava pedaços MP4 de 5 minutos na pasta `recordings` do cartão. Em **Manter até**, escolha por
quantos dias guardar (ou até encher o cartão); em **Deixar livre**, quanto do cartão fica vazio. Passado isso, ela
apaga os mais antigos. A lista da página mostra as 10 mais recentes, filtra por dia e hora e baixa cada pedaço. A gravação é só de imagem, sem som. Um pedaço que
estava sendo gravado numa queda de energia se perde; os anteriores ficam.

## Ajustes da página

- **Vídeo:** resolução do vídeo leve e microfone (Média, Baixa, Alta ou Desligado). Câmera perto do aparelho que toca o
  som dá eco que cresce até apitar (microfonia): use fone ou afaste os dois.
- **Imagem:** brilho, contraste, saturação, nitidez, espelhar, virar e data e hora no vídeo.
- **Visão noturna e luzes:** automático, ligado ou desligado.
- **Wi-Fi:** procurar redes, trocar a rede e o nome da câmera.
- **Rede:** endereço por DHCP ou fixo (endereço, máscara, gateway e DNS) e proxy.
- **Data e hora:** fuso e servidor de hora.
- **Sistema:** idioma, SSH, versão, atualizar, reiniciar, registro e Sobre.

### SSH

Desligado de fábrica. Em Sistema, defina a senha e ligue. Entre com `ssh root@<endereço>`. A senha fica só no cartão e na memória: a câmera não guarda nada.
Para entrar com chave, ponha as chaves públicas em `xiaofang/ssh/authorized_keys` no cartão e reinicie.

## Segurança

O Linux da câmera é antigo (kernel 2.6.35) e não dá para trocar. Ponha a câmera numa rede de convidados ou separada, bloqueie a saída dela para a internet no roteador e nunca abra porta da câmera para fora.

## Problemas

- **A câmera não entra no Wi-Fi:** abra o `xiaofang/boot.log` do cartão no computador. Confira o `wifi.txt` e ponha de novo.
- **Endereço fixo errado e a câmera sumiu:** tire o cartão, apague as linhas que começam com `NET_` no `xiaofang/config.txt` e ponha o cartão de volta.
- **Esqueci a senha:** tire o cartão, apague as linhas `USER=` e `HA1=` do `xiaofang/config.txt` e ponha de volta. A página pede uma senha nova.
- **Nada acontece:** o firmware da câmera pode ser novo demais. Veja "Voltar o firmware".
- **NVR ou Frigate:** veja `docs/NVR-E-FRIGATE.md`.

## Desinstalar

Desligue a câmera e tire o cartão. Ela volta a ser como saiu da fábrica.

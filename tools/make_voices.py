"""Voices of the river, in Lingala and French (ElevenLabs). Usage: python3 make_voices.py <raw folder>"""
import json, os, sys, urllib.request, subprocess
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'assets', 'audio', 'voix'); RAW = sys.argv[1]; os.makedirs(OUT, exist_ok=True); os.makedirs(RAW, exist_ok=True)
M1, M2, M3, F1, F2 = 'nPczCjzI2devNBz1zQrb', 'JBFqnCBsd6RMkjVDRZzb', 'IKne3meq5aSn9XLyUdCD', 'EXAVITQu4vr4xnSDxMaL', 'XrExE9yKIg1WjnnlVkGX'
L = dict(
  salut_1=(M1, "Mbote na yo, capita!"), salut_2=(F1, "Mbote! Boni?"), salut_3=(M3, "Mbote ndeko, sango nini?"),
  embarque_1=(M1, "Tokei! Bato nyonso bamati?"), embarque_2=(F1, "Papa, tozali kokende na Brazza. Malembe malembe!"),
  arrive_1=(M3, "Tokomi! Merci mingi, capita."), arrive_2=(F2, "Merci mingi, Nzambe apambola yo!"),
  vite_1=(F1, "Malembe! Mai ezali makasi!"), choc_1=(M3, "Eh! Keba, capita! Keba!"), choc_2=(F2, "Mama na ngai! Keba na bwato!"),
  peche_1=(M1, "Mbisi ebele lelo!"), peche_2=(M1, "Benda monyama! Benda, benda!"), peche_3=(M2, "Mbisi eza te awa. Toluka esika mosusu."),
  marche_1=(F1, "Mbisi ya sika! Mbisi ya sika, mama, yaka kosomba!"), marche_2=(F2, "Makemba! Pondu! Fufu ya malonga!"), marche_3=(M3, "Mai ya malili! Mai ya pio!"), marche_4=(M2, "Brazza, Brazza, Brazza! Encore deux places, on y va!"),
  mission_1=(M2, "Capitaine, j'ai des voyageurs pour l'autre rive. Vous partez?"), mission_2=(M2, "Doucement avec la marchandise, le fleuve ne pardonne pas."), course_1=(M2, "Prêts? Mosala ebandi!"), panne_1=(M3, "Essence esili, capita..."))
for n, (v, t) in L.items():
    p = f'{RAW}/{n}.mp3'
    if not os.path.exists(p):
        r = urllib.request.Request(f'https://api.elevenlabs.io/v1/text-to-speech/{v}?output_format=mp3_44100_128', json.dumps(dict(text=t, model_id='eleven_v3', voice_settings=dict(stability=.5))).encode(), {'content-type': 'application/json'})
        open(p, 'wb').write(urllib.request.urlopen(r, timeout=90).read())
    subprocess.run(['ffmpeg', '-y', '-v', 'error', '-i', p, '-ac', '1', '-ar', '32000', '-af', 'silenceremove=start_periods=1:start_threshold=-45dB,highpass=f=110,loudnorm=I=-17', '-c:a', 'libvorbis', '-q:a', '3', f'{OUT}/{n}.ogg'], check=True); print(n, len(t))

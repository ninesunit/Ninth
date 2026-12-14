# Nyx's voice

`Nyx_voice_training.ipynb` trains Nyx's voice on a free Colab GPU and packages it for the app.

Open it straight from GitHub: https://colab.research.google.com/github/ninesunit/Ninth/blob/HEAD/voice/Nyx_voice_training.ipynb

**Never commit voice recordings or trained voices to this repo — it's public.** The notebook takes the clips by
upload, and the resulting `nyx-voice.zip` goes into the vault (`Nyx/System/Voices/`) or Settings › Voice › Import.

Pipeline: dataset zip (`metadata.csv` + wavs) + any extra recordings (Whisper-transcribed and split) → Piper
(piper1-gpl) fine-tune from the Lessac medium checkpoint → ONNX + sherpa-onnx metadata + `tokens.txt` +
`espeak-ng-data/` → `nyx-voice.zip`.

"""Speaks lines in the voices of the village's children with the open model Qwen3-TTS (Apache 2.0), on the processor.

A voice is a short recording in tools/audio/voices/children/, made by the model's VoiceDesign from the description in
children.json there: nobody's voice. The Base model says every other line in it. Used by make_talk_voices.py --model.
Needs: pip install qwen-tts, and huggingface.co/Qwen/Qwen3-TTS-12Hz-1.7B-Base in a folder (4.3 GB).
"""
from __future__ import annotations

import json
from pathlib import Path

import soundfile as sf
import torch
from qwen_tts import Qwen3TTSModel

TOKENS_A_SECOND = 12.5
SEED = 100


class ChildVoices:
    def __init__(self, model: Path, voices: Path) -> None:
        self.model = Qwen3TTSModel.from_pretrained(str(model), device_map="cpu", dtype=torch.bfloat16)
        self.voices = voices
        self.said = {v["file"]: v["says"] for v in json.loads((voices / "children.json").read_text(encoding="utf-8")).values()}
        self.prompts: dict[str, object] = {}

    def say(self, voice: str, words: str, to: Path, attempt: int = 0) -> None:
        if voice not in self.prompts:
            self.prompts[voice] = self.model.create_voice_clone_prompt(ref_audio=str(self.voices / voice), ref_text=self.said[voice])
        torch.manual_seed(SEED + attempt)
        longest = int((4.0 + len(words) / 8.0) * TOKENS_A_SECOND)       # without a limit a line now and then never ends
        waves, rate = self.model.generate_voice_clone(text=words, language="English", voice_clone_prompt=self.prompts[voice], max_new_tokens=longest)
        sf.write(to, waves[0], rate)

#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""《矢量群岛》第十二阶段 · 两首原创背景音乐的离线合成器。

只用 Python 标准库 + numpy 离线合成（游戏运行时不需要 Python / 音频库），
所有素材都是本脚本里的数学波形，不含任何网络素材、采样或人声。

生成物（16-bit PCM WAV，单声道）：
  * assets/audio/bgm_menu.wav —— 主菜单：轻快的热带小岛小调（35.556 s，无缝循环）
  * assets/audio/bgm_game.wav —— 正式对局：非常轻量的氛围铺底（48.000 s，无缝循环）

用法（项目根目录或任意目录均可）：
    python tools/gen_phase12_bgm.py            # 生成两首 WAV
    python tools/gen_phase12_bgm.py --check    # 生成 + 复查（电平/接缝/字节级确定性）

============ 主菜单 bgm_menu.wav（轻快） ============
* 速度：108 BPM，4/4，16 小节 = 35.5556 s（每拍 24500、八分 12250、十六分 6125 个采样，全在网格上）。
* 调式：C 大调五声音阶（C D E G A）旋律；和弦走 I–vi–IV–V 的明亮进行。
* 结构：
      A   (1–4 小节)  C  | Am7  | Fmaj7 | G6      主题陈述
      A2  (5–8 小节)  C  | Em7  | Fmaj7 | G6      主题变奏（上行加花）
      B   (9–12 小节) Fmaj7 | G6 | Em7 | Am7      抬升段（拨弦改琶音、拍手减弱）
      A3  (13–16 小节) C | Am7 | Fmaj7 | G7       主题回归 + 属七解决回主和弦
* 配器（全部加法/物理启发式合成）：
      lead   木琴/马林巴主旋律（基频 + 调音 4 次泛音 + 极轻槌击噪声）
      glock  钟琴：对长音做高八度（不超过 G6）轻柔叠奏，添一点亮光
      pluck  拨弦/尤克里里：A 段轻快“D . D U . U D U”扫弦；B 段改为分解琶音
      bass   轻快贝斯：根音—五度—半音级进接近音（圆润正弦 + 少量泛音）
      kick   很轻的软底鼓（0 / 2 / 3.5 拍）
      shaker 16 分轻沙锤（重音在正拍）
      clap   第 2、4 拍的轻拍手（多段噪声簇）
      tick   3-2 拉丁木鱼/响棒式轻点（两小节一循环）
* 循环：整段按模 N 周期合成（所有音符/鼓点/混响尾巴都回绕到开头），
        再用循环 FFT 做去直流/次声高通与循环混响，因此首尾是同一连续波形，
        不需要也不做结尾淡出。
* 长度对齐（重要，Godot 4.7.2 实测）：本机 Godot 4.7.2 的 AudioStreamWAV 前向循环在
        loop_end 不是 256 帧整数倍时，回绕处会越界读到 1 帧垃圾数据（接缝处出现单个
        OOB 采样；我用 AudioStreamPlayback.mix_audio() 实测确认）。因此两首曲子的
        总帧数都取 256 的整数倍：menu 1,568,000 = 256×6125（108 BPM 下 64 拍正好整除），
        game 1,536,000 = 256×6000。GameAudio 运行时再确保 loop_end = 总帧数。
        改动 BPM / 小节数 / 采样率时请保持 `MENU_SAMPLES % 256 == 0` 与
        `GAME_SAMPLES % 256 == 0`（--check 会校验），否则 Godot 的循环接缝会有一个坏采样。

============ 正式对局 bgm_game.wav（非常轻量） ============
* 速度：60 BPM 的“呼吸感”，4/4，12 小节 = 48.000 s（32000 Hz 单声道，~2.93 MB）。
* 调式：A 小调五声音阶（A C D E G）与 C 大调同音列，是主菜单的关系小调；
  柔和铺底和弦 Am9 → Fmaj9 → Cmaj7 → Em7 → Dm9 → Am9（每和弦 8 s，2 s 等功率交叠）。
* 器乐与事件（极简、无强鼓点）：
      pad     暖色失谐正弦铺底（每个音 3 层 ±cents 慢 LFO 合唱，低通 1.4 kHz）
      bass    低音持续根音（正弦 + 少量泛音，随和弦缓慢换根）
      air     潮汐空气底噪：带通噪声每小节（4 s）缓起缓落一次 + 8 s 慢呼吸（“环境脉冲”）
      kalimba 卡林巴单音动机：24 个音 / 48 s（平均 2 s 一个音），长衰减、很稀疏：
                1–2 小节  E5 – A5 – G5 – E5      （Am9）
                3–4 小节  C5 – E5 – D5 – C5      （Fmaj9）
                5–6 小节  E5 – G5 – A5 – G5      （Cmaj7）
                7–8 小节  D5 – E5 – G5 – D5      （Em7）
                9–10 小节 A4 – C5 – D5 – C5      （Dm9）
                11–12 小节 E5 – D5 – C5 – A4     （Am9，落回主音）
      glock   钟琴点缀：6 个极轻的高音单音（E6/C6/G6/E6/D6/E6），重混响、像远处的风铃
* 循环：同样为模 N 周期合成；铺底和弦以 2 s 等功率交叉淡化首尾相接（循环接缝
        正好落在最后一次交叠中间），空气底噪用整段长度 FFT 滤波（严格周期），
        混响为循环卷积，因此接缝与普通相邻采样点一样平滑。

============ 母带与电平 ============
* 每件乐器先按目标 RMS 归一（见 MENU_STEM_RMS_DB / GAME_STEM_RMS_DB），再叠加；
* 母带先做循环 FFT 的 28 Hz 高通去直流，再迭代“RMS 归一 + 软膝限幅（只压最高
  约 22% 的峰值）”到目标 RMS 与峰值上限（MENU_TARGET_RMS_DB 等）。
* 固定随机种子（SEED_MENU / SEED_GAME），无时间戳、无平台相关随机源；
  重复运行产物逐字节一致。全部事件表都在下方常量中，改音符/和弦/段落只改表即可。
"""

from __future__ import annotations

import argparse
import hashlib
import math
import sys
import wave
from pathlib import Path

import numpy as np

# ============================================================================
# 路径、随机种子、母带目标
# ============================================================================

ROOT = Path(__file__).resolve().parent.parent
AUDIO_DIR = ROOT / "assets" / "audio"
MENU_PATH = AUDIO_DIR / "bgm_menu.wav"
GAME_PATH = AUDIO_DIR / "bgm_game.wav"

SEED_MENU = 20261223          # 固定随机种子：只影响噪声/相位/LFO，不影响音高节奏
SEED_GAME = 20261224

# 主菜单：约 -18 ~ -14 dBFS RMS，峰值 ≤ -2 dBFS
MENU_TARGET_RMS_DB = -16.2
MENU_CEILING_DB = -2.2

# 正式对局：约 -22 ~ -18 dBFS RMS，峰值 ≤ -3 dBFS（明显低于主菜单）
GAME_TARGET_RMS_DB = -20.0
GAME_CEILING_DB = -3.2

# 两首曲子各轨的“整段 RMS”目标（dBFS，母带归一之前）。
# 数值相差多少 dB，就是各声部在混音中的相对能量；峰值由软膝限幅兜底。
MENU_STEM_RMS_DB = {
    "lead": -24.0,     # 主旋律（木琴/马林巴）
    "glock": -31.5,    # 钟琴高八度叠奏（比主旋律低 7.5 dB）
    "pluck": -27.0,    # 尤克里里扫弦/琶音（低 3 dB）
    "bass": -29.0,     # 轻快贝斯（低 5 dB）
    "kick": -36.0,     # 软底鼓（低 12 dB）
    "shaker": -39.5,   # 轻沙锤（低 15.5 dB；短促噪声，峰值也不能盖过旋律）
    "clap": -42.0,     # 轻拍手（低 18 dB；拍手是瞬态，RMS 要压得比听感更低）
    "tick": -44.5,     # 木鱼/响棒轻点（低 20.5 dB）
}
MENU_REVERB_RMS_DB = -35.0

GAME_STEM_RMS_DB = {
    "pad": -22.0,      # 柔和铺底（主体）
    "bass": -25.0,     # 持续低音根音（比 pad 低 3 dB）
    "kalimba": -25.5,  # 卡林巴单音动机（比 pad 低 3.5 dB，稀疏但清晰）
    "glock": -33.5,    # 远处风铃般的钟琴点缀
    "air": -40.5,      # 极轻潮汐空气底噪
}
GAME_REVERB_RMS_DB = -32.5


# ============================================================================
# 基础工具：音高、分贝、包络、循环放置、FFT 滤波/混响
# ============================================================================

TWO_PI = 2.0 * math.pi
TAU = 2.0 * math.pi


def midi_to_hz(midi: float) -> float:
    """MIDI 音高 → 频率（A4 = 69 = 440 Hz）。"""
    return 440.0 * (2.0 ** ((midi - 69.0) / 12.0))


def db_to_lin(db: float) -> float:
    return 10.0 ** (db / 20.0)


def lin_to_db(lin: float) -> float:
    return 20.0 * math.log10(max(float(lin), 1e-12))


def rms_lin(x: np.ndarray) -> float:
    return float(np.sqrt(np.mean(np.square(x, dtype=np.float64))))


def rms_db(x: np.ndarray) -> float:
    return lin_to_db(rms_lin(x))


def peak_db(x: np.ndarray) -> float:
    return lin_to_db(float(np.max(np.abs(x))))


def set_rms(x: np.ndarray, target_db: float) -> np.ndarray:
    """把一整轨缩放到指定 RMS（不改变波形形状，不会触发削波）。"""
    cur = rms_lin(x)
    if cur < 1e-12:
        raise ValueError("静音轨无法归一化")
    return x * (db_to_lin(target_db) / cur)


def env_attack(t: np.ndarray, attack_s: float) -> np.ndarray:
    """0 → 1 的升余弦起音，保证第一个采样从 0 开始（无咔哒）。"""
    return 0.5 - 0.5 * np.cos(np.pi * np.clip(t / attack_s, 0.0, 1.0))


def tail_fade(y: np.ndarray, sr: int, ms: float = 18.0) -> np.ndarray:
    """把单音末尾平滑收到 0，并保证首采样为 0（此后会回绕放置，不产生接缝）。"""
    k = min(len(y), max(2, int(round(sr * ms / 1000.0))))
    y[-k:] *= 0.5 + 0.5 * np.cos(np.pi * np.arange(1, k + 1) / k)
    y[0] = 0.0
    return y


def place_wrap(buf: np.ndarray, start: int, data: np.ndarray, gain: float = 1.0) -> None:
    """把一段声音按模 N 回绕地叠加进循环缓冲（尾巴绕到开头，循环无缝的关键）。"""
    n = buf.shape[0]
    data = np.asarray(data, dtype=np.float64)
    if gain != 1.0:
        data = data * gain
    pos = 0
    total = len(data)
    start = int(start) % n
    while pos < total:
        take = min(n - start, total - pos)
        buf[start:start + take] += data[pos:pos + take]
        pos += take
        start = 0


def band_noise(rng: np.random.Generator, n: int, sr: int, lo: float, hi: float,
               order: float = 2.0) -> np.ndarray:
    """长度为 n 的带通噪声（频谱整形，循环/单发皆可；这里保证 RMS = 1）。

    对整段长度 n 的噪声做 FFT 整形，数学上就是严格周期信号（用于空气底噪）。
    对短促单发（沙锤/拍手）来说，配合首尾到 0 的包络也不会产生边缘跳变。
    """
    w = rng.standard_normal(n)
    spec = np.fft.rfft(w)
    f = np.fft.rfftfreq(n, d=1.0 / sr)
    g = np.ones_like(f)
    if lo > 0.0:
        g *= 1.0 / np.sqrt(1.0 + (lo / np.maximum(f, 1e-6)) ** (2.0 * order))
    if hi > 0.0:
        g *= 1.0 / np.sqrt(1.0 + (f / hi) ** (2.0 * order))
    y = np.fft.irfft(spec * g, n=n)
    return y / (rms_lin(y) + 1e-12)


def circular_eq(x: np.ndarray, sr: int, hp: float | None = None, lp: float | None = None,
                hp_order: float = 2.0, lp_order: float = 1.5) -> np.ndarray:
    """整段循环 FFT 的柔和高低通（严格保持首尾周期连续）。"""
    n = len(x)
    spec = np.fft.rfft(x)
    f = np.fft.rfftfreq(n, d=1.0 / sr)
    g = np.ones_like(f)
    if hp is not None:
        g *= 1.0 / np.sqrt(1.0 + (hp / np.maximum(f, 1e-6)) ** (2.0 * hp_order))
    if lp is not None:
        g *= 1.0 / np.sqrt(1.0 + (f / lp) ** (2.0 * lp_order))
    return np.fft.irfft(spec * g, n=n)


def circular_convolve(x: np.ndarray, ir: np.ndarray) -> np.ndarray:
    """循环卷积混响：尾巴自然绕回开头，循环接缝不产生断裂。"""
    n = len(x)
    return np.fft.irfft(np.fft.rfft(x) * np.fft.rfft(ir, n=n), n=n)


def make_reverb_ir(rng: np.random.Generator, sr: int, tau: float, length_s: float,
                   lo: float, hi: float, predelay_s: float = 0.02) -> np.ndarray:
    """合成混响冲激响应：带通指数衰减噪声 + 几粒早期反射，能量归一。"""
    n = int(round(sr * length_s))
    t = np.arange(n) / sr
    noise = band_noise(rng, n, sr, lo, hi, order=1.6)
    env = np.exp(-t / tau) * env_attack(t, 0.012)
    ir = noise * env
    pre = int(round(sr * predelay_s))
    ir = np.concatenate([np.zeros(pre), ir])[:n]
    # 几粒柔和的早期反射（很小，只为让空间感不空）
    for dt, gain in ((0.013, 0.22), (0.027, -0.16), (0.041, 0.11), (0.061, -0.07)):
        idx = pre + int(round(dt * sr))
        k = 96
        if idx + k < n:
            t2 = np.arange(k) / sr
            ir[idx:idx + k] += gain * env_attack(t2, 0.002) * np.exp(-t2 / 0.008) * rng.standard_normal(k) * 0.5
    ir /= (math.sqrt(float(np.sum(ir * ir))) + 1e-12)
    return ir


def soft_clip(x: np.ndarray, ceiling: float) -> np.ndarray:
    """软膝限幅：0.78*ceiling 以下完全线性；以上用 tanh 平滑压到 ceiling 以内。"""
    knee = 0.78 * ceiling
    ax = np.abs(x)
    y = x.copy()
    m = ax > knee
    if np.any(m):
        span = ceiling - knee
        y[m] = np.sign(x[m]) * (knee + span * np.tanh((ax[m] - knee) / span))
    return y


def master_chain(x: np.ndarray, sr: int, target_rms_db: float, ceiling_db: float,
                 hp_hz: float = 28.0) -> np.ndarray:
    """母带：循环高通去直流 → “RMS 归一 + 软膝限幅”迭代到目标。

    * 高通/限幅都是无记忆或循环 FFT 操作，不会破坏首尾周期性；
    * 未过膝的样本完全不改动，只有最高约 22% 的峰值会被柔和地压一下，
      因此循环接缝与普通相邻采样点一样平滑。
    """
    n = len(x)
    x = x - float(np.mean(x))
    x = circular_eq(x, sr, hp=hp_hz, hp_order=2.0)
    ceiling = db_to_lin(ceiling_db)
    target = db_to_lin(target_rms_db)
    x = x * (target / rms_lin(x))
    for _ in range(48):
        if float(np.max(np.abs(x))) <= ceiling:
            break
        x = soft_clip(x, ceiling)
        x = x * (target / rms_lin(x))
    if float(np.max(np.abs(x))) > ceiling:
        x = soft_clip(x, ceiling)
    return x


def to_pcm16(x: np.ndarray) -> np.ndarray:
    """浮点 [-1,1] → 16-bit 小端 PCM（四舍五入，无抖动以保持确定性）。"""
    return np.clip(np.rint(x * 32767.0), -32768, 32767).astype("<i2")


def pcm16_bytes(x: np.ndarray) -> bytes:
    return to_pcm16(x).tobytes()


def write_wav(path: Path, x: np.ndarray, sr: int) -> None:
    """写 16-bit PCM 单声道 WAV（标准 44 字节头，不写元数据/时间戳）。"""
    path.parent.mkdir(parents=True, exist_ok=True)
    pcm = to_pcm16(x)
    with wave.open(str(path), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(sr)
        w.writeframes(pcm.tobytes())


# ============================================================================
# 乐器合成（全部原创数学波形，无采样）
# ============================================================================

def synth_mallet(midi: float, ring_s: float, sr: int, rng: np.random.Generator,
                 vel: float = 1.0, bright: float = 1.0) -> np.ndarray:
    """木琴/马林巴单音：暖木质感 = 基频 + 调音 4 次泛音 + 极短槌击噪声。"""
    f = midi_to_hz(midi)
    tau = float(np.clip(0.34 * (523.25 / f) ** 0.45, 0.13, 0.52))
    length = float(np.clip(ring_s + 0.30, 0.40, 1.75))
    n = int(sr * length)
    t = np.arange(n) / sr
    y = np.zeros(n)
    y += 1.00 * env_attack(t, 0.0035) * np.exp(-t / tau) * np.sin(TAU * f * t)
    # 马林巴的调音第 4 泛音（决定“木条”味，衰减很快）
    y += 0.21 * bright * env_attack(t, 0.0018) * np.exp(-t / (tau * 0.30)) * np.sin(TAU * 4.0 * f * t + 0.35)
    # 更高的“敲击亮光”，压得很低，避免刺耳
    y += 0.05 * bright * env_attack(t, 0.0010) * np.exp(-t / (tau * 0.11)) * np.sin(TAU * 9.9 * f * t)
    # 槌头轻击噪声（带通 140–1500 Hz，6 ms 衰减）
    knock = band_noise(rng, n, sr, 140.0, 1500.0, order=1.5) * np.exp(-t / 0.006) * env_attack(t, 0.0008)
    y += 0.045 * knock
    y *= vel
    return tail_fade(y, sr, 22.0)


def synth_glock(midi: float, sr: int, rng: np.random.Generator, vel: float = 1.0,
                damp: float = 1.0) -> np.ndarray:
    """钟琴单音：基频 + 非谐泛音（2.76 / 5.40 / 8.93 倍）+ 轻微拍频。"""
    f = midi_to_hz(midi)
    tau = float(np.clip(0.80 * (1046.5 / f) ** 0.5, 0.30, 1.05)) * damp
    n = int(sr * min(4.2 * tau, 2.8))
    t = np.arange(n) / sr
    y = np.zeros(n)
    for ratio, amp, decay in ((1.0, 1.00, 1.00), (2.76, 0.22, 0.34),
                              (5.40, 0.075, 0.13), (8.93, 0.028, 0.06)):
        fk = f * ratio
        if fk >= 0.44 * sr:
            continue
        y += amp * env_attack(t, 0.002) * np.exp(-t / (tau * decay)) * np.sin(TAU * fk * t)
    # 极轻的失谐副本 → 缓慢拍频（风铃声的“闪”）
    y += 0.42 * env_attack(t, 0.002) * np.exp(-t / tau) * np.sin(TAU * f * 1.0018 * t)
    y *= vel
    return tail_fade(y, sr, 35.0)


def synth_pluck(midi: float, sr: int, rng: np.random.Generator, vel: float = 1.0,
                ring: float = 1.0, bright: float = 0.95) -> np.ndarray:
    """拨弦（尤克里里/尼龙弦）：加法弦泛音 + 轻微非谐性 + 极短拨片噪声。"""
    f = midi_to_hz(midi)
    tau = float(np.clip(0.36 * (330.0 / f) ** 0.32, 0.13, 0.62)) * ring
    n = int(sr * min(5.5 * tau, 1.5))
    t = np.arange(n) / sr
    y = np.zeros(n)
    kmax = int(min(12, max(1, int(0.42 * sr // f))))
    for k in range(1, kmax + 1):
        fk = f * k * math.sqrt(1.0 + 0.00012 * k * k)
        amp = (1.0 / k ** 1.22) * (bright ** (0.5 * (k - 1)))
        tk = tau / (1.0 + 0.24 * (k - 1))
        att = 0.0018 + 0.00025 * k
        y += amp * env_attack(t, att) * np.exp(-t / tk) * np.sin(TAU * fk * t + 0.15 * k)
    pick = band_noise(rng, n, sr, 1600.0, 6500.0, order=1.6) * np.exp(-t / 0.004) * env_attack(t, 0.0006)
    y += 0.055 * bright * pick
    y *= vel
    return tail_fade(y, sr, 15.0)


def synth_bass(midi: float, sr: int, dur_s: float, rng: np.random.Generator,
               vel: float = 1.0) -> np.ndarray:
    """轻快贝斯单音：圆润基频 + 少量泛音 + 拨弦闷响，门控后平滑收尾。"""
    f = midi_to_hz(midi)
    release = 0.09
    n = int(sr * (dur_s + release + 0.02))
    t = np.arange(n) / sr
    att = env_attack(t, 0.010)
    body = np.where(t < dur_s, 1.0,
                    0.5 + 0.5 * np.cos(np.pi * np.clip((t - dur_s) / release, 0.0, 1.0)))
    decay = 0.62 + 0.38 * np.exp(-t / 0.42)
    env = att * body * decay
    y = 1.00 * np.sin(TAU * f * t)
    y += 0.30 * np.exp(-t / 0.25) * np.sin(TAU * 2.0 * f * t + 0.25)
    y += 0.10 * np.exp(-t / 0.12) * np.sin(TAU * 3.0 * f * t + 0.5)
    y += 0.035 * np.exp(-t / 0.018) * np.sin(TAU * 4.0 * f * t + 0.2)
    y *= env * vel
    thump = band_noise(rng, n, sr, 70.0, 700.0, order=1.4) * np.exp(-t / 0.008) * env_attack(t, 0.001)
    y += 0.035 * thump
    return tail_fade(y, sr, 12.0)


def synth_kick(sr: int, vel: float = 1.0) -> np.ndarray:
    """很轻的软底鼓：音高从 ~122 Hz 滑到 48 Hz 的圆润正弦，无硬 click。"""
    n = int(sr * 0.38)
    t = np.arange(n) / sr
    f = 48.0 + 74.0 * np.exp(-t / 0.032)
    phase = TAU * np.cumsum(f) / sr
    env = env_attack(t, 0.004) * np.exp(-t / 0.105)
    y = (np.sin(phase) + 0.12 * np.sin(2.0 * phase)) * env
    return tail_fade(y * vel, sr, 30.0)


def synth_shaker(sr: int, rng: np.random.Generator, accent: bool = False) -> np.ndarray:
    """轻沙锤：3.2–10.5 kHz 带通噪声，短促起音 + 约 25 ms 的沙沙尾。"""
    n = int(sr * 0.085)
    t = np.arange(n) / sr
    w = band_noise(rng, n, sr, 3200.0, 10500.0, order=1.3)
    env = env_attack(t, 0.008 if accent else 0.006) * np.exp(-t / (0.030 if accent else 0.022))
    y = w * env
    y /= float(np.max(np.abs(y))) + 1e-12
    return tail_fade(y, sr, 12.0)


def synth_clap(sr: int, rng: np.random.Generator) -> np.ndarray:
    """轻拍手：三粒 10 ms 间隔的带通噪声簇 + 短尾，柔和不炸。"""
    n = int(sr * 0.28)
    t = np.arange(n) / sr
    w = band_noise(rng, n, sr, 750.0, 4200.0, order=1.4)
    env = np.zeros(n)
    for dt, amp, tau in ((0.0, 0.55, 0.005), (0.010, 0.75, 0.006), (0.021, 1.0, 0.055)):
        tt = t - dt
        env += np.where(tt >= 0.0, amp * np.exp(-np.maximum(tt, 0.0) / tau), 0.0)
    env *= env_attack(t, 0.0015)
    body = band_noise(rng, n, sr, 450.0, 1600.0, order=1.4) * env
    y = (0.80 * w + 0.35 * body) * env
    y /= float(np.max(np.abs(y))) + 1e-12
    return tail_fade(y, sr, 20.0)


def synth_tick(sr: int, rng: np.random.Generator) -> np.ndarray:
    """木鱼/响棒轻点：两个短促共振正弦 + 一点噪声，3-2 clave 用。"""
    n = int(sr * 0.09)
    t = np.arange(n) / sr
    env = env_attack(t, 0.0012) * np.exp(-t / 0.013)
    y = np.sin(TAU * 1320.0 * t) * env
    y += 0.55 * np.sin(TAU * 1980.0 * t + 0.4) * np.exp(-t / 0.008) * env_attack(t, 0.001)
    y += 0.18 * band_noise(rng, n, sr, 900.0, 5000.0, order=1.5) * np.exp(-t / 0.004) * env_attack(t, 0.0008)
    y /= float(np.max(np.abs(y))) + 1e-12
    return tail_fade(y, sr, 10.0)


def synth_kalimba(midi: float, sr: int, rng: np.random.Generator, vel: float = 1.0,
                  ring: float = 1.0) -> np.ndarray:
    """卡林巴单音：柔和基频长衰减 + 簧片“叮”高泛音（5.42 倍附近，很快消失）。"""
    f = midi_to_hz(midi)
    tau = float(np.clip(0.82 * (523.25 / f) ** 0.42, 0.42, 1.15)) * ring
    n = int(sr * min(5.0 * tau, 3.6))
    t = np.arange(n) / sr
    y = np.zeros(n)
    y += 1.00 * env_attack(t, 0.0045) * np.exp(-t / tau) * np.sin(TAU * f * t)
    y += 0.20 * env_attack(t, 0.0030) * np.exp(-t / (tau * 0.42)) * np.sin(TAU * 2.0 * f * t + 0.2)
    y += 0.09 * env_attack(t, 0.0020) * np.exp(-t / (tau * 0.17)) * np.sin(TAU * 3.0 * f * t + 0.5)
    # 卡林巴金属簧片的短促高泛音（衰减很快，只给单音一点“叮”的清晰度，不刺耳）
    y += 0.20 * env_attack(t, 0.0012) * np.exp(-t / (tau * 0.070)) * np.sin(TAU * 5.42 * f * t)
    y += 0.070 * env_attack(t, 0.0010) * np.exp(-t / (tau * 0.040)) * np.sin(TAU * 8.2 * f * t + 0.3)
    click = band_noise(rng, n, sr, 1400.0, 5200.0, order=1.5) * np.exp(-t / 0.005) * env_attack(t, 0.0008)
    y += 0.045 * click
    y *= vel
    return tail_fade(y, sr, 30.0)


# ============================================================================
# 主菜单 bgm_menu.wav —— 108 BPM / C 大调五声音阶 / 16 小节
# ============================================================================

MENU_SR = 44100
MENU_BPM = 108.0
MENU_BARS = 16
MENU_BEATS_PER_BAR = 4
MENU_BEAT_SAMPLES = MENU_SR * 60.0 / MENU_BPM          # = 24500，正好整数
MENU_SAMPLES = int(round(MENU_BARS * MENU_BEATS_PER_BAR * MENU_BEAT_SAMPLES))  # 1_568_000
# 108 BPM 是为循环长度对齐特意选的：16 小节 × 4 拍 × 24500 = 1,568,000 = 256 × 6125。
# （112 BPM 时是 1,512,000，不是 256 的整数倍，Godot 4.7.2 的 WAV 循环回绕会读 1 帧越界数据。）

MENU_SECTIONS = [
    ("A", 0, 4),    # 主题陈述   C | Am7 | Fmaj7 | G6
    ("A2", 4, 8),   # 主题变奏   C | Em7 | Fmaj7 | G6
    ("B", 8, 12),   # 抬升对比   Fmaj7 | G6 | Em7 | Am7（拨弦改琶音、拍手减弱）
    ("A3", 12, 16), # 主题回归   C | Am7 | Fmaj7 | G7 → 回到 C
]

# 每小节一个和弦（16 小节）
MENU_PROGRESSION = [
    "C", "Am7", "Fmaj7", "G6",
    "C", "Em7", "Fmaj7", "G6",
    "Fmaj7", "G6", "Em7", "Am7",
    "C", "Am7", "Fmaj7", "G7",
]

# 拨弦和弦排列（MIDI）：都放在 G3–C5 的温暖中低区，给旋律让路
MENU_VOICINGS = {
    "C":     [60, 64, 67, 72],   # C4 E4 G4 C5
    "Am7":   [57, 60, 64, 67],   # A3 C4 E4 G4
    "Fmaj7": [53, 57, 60, 64],   # F3 A3 C4 E4
    "G6":    [55, 59, 62, 64],   # G3 B3 D4 E4
    "Em7":   [52, 55, 59, 62],   # E3 G3 B3 D4
    "G7":    [55, 59, 62, 65],   # G3 B3 D4 F4
}

# 贝斯根音与五度（MIDI）
MENU_BASS_ROOT = {"C": 36, "Am7": 45, "Fmaj7": 41, "G6": 43, "Em7": 40, "G7": 43}
MENU_BASS_FIFTH = {"C": 43, "Am7": 52, "Fmaj7": 48, "G6": 50, "Em7": 47, "G7": 50}
_C_MAJOR_PCS = {0, 2, 4, 5, 7, 9, 11}

# 主旋律：C 大调五声音阶（C D E G A），全部是 C5–D6 的木琴/马林巴音域。
# 每条 = (小节下标 0..15, 小节内拍位 0..4, MIDI 音高, 时值拍数, 力度)
MENU_MELODY = [
    # ---- A (1–4 小节) 主题：“mi sol la— sol mi re— / do mi re do re mi—”
    (0, 0.0, 76, 0.5, 0.86), (0, 0.5, 79, 0.5, 0.82), (0, 1.0, 81, 1.0, 0.95),
    (0, 2.0, 79, 0.5, 0.84), (0, 2.5, 76, 0.5, 0.80), (0, 3.0, 74, 1.0, 0.88),
    (1, 0.0, 72, 1.0, 0.88), (1, 1.0, 76, 0.5, 0.82), (1, 1.5, 74, 0.5, 0.78),
    (1, 2.0, 72, 0.5, 0.82), (1, 2.5, 74, 0.5, 0.82), (1, 3.0, 76, 1.0, 0.90),
    (2, 0.0, 81, 0.5, 0.88), (2, 0.5, 79, 0.5, 0.82), (2, 1.0, 76, 1.0, 0.92),
    (2, 2.0, 79, 0.5, 0.84), (2, 2.5, 81, 0.5, 0.88), (2, 3.0, 84, 1.0, 0.96),
    (3, 0.0, 81, 1.0, 0.92), (3, 1.0, 79, 0.5, 0.82), (3, 1.5, 76, 0.5, 0.80),
    (3, 2.0, 74, 1.0, 0.86), (3, 3.0, 76, 0.5, 0.82), (3, 3.5, 79, 0.5, 0.84),

    # ---- A2 (5–8 小节) 变奏：加入 C6 高音与更碎的八分音符
    (4, 0.0, 76, 0.5, 0.86), (4, 0.5, 79, 0.5, 0.84), (4, 1.0, 81, 0.5, 0.88),
    (4, 1.5, 84, 0.5, 0.94), (4, 2.0, 81, 0.5, 0.86), (4, 2.5, 79, 0.5, 0.82),
    (4, 3.0, 76, 1.0, 0.90),
    (5, 0.0, 74, 0.5, 0.84), (5, 0.5, 76, 0.5, 0.84), (5, 1.0, 79, 1.0, 0.92),
    (5, 2.0, 76, 0.5, 0.82), (5, 2.5, 74, 0.5, 0.80), (5, 3.0, 72, 1.0, 0.86),
    (6, 0.0, 76, 0.5, 0.84), (6, 0.5, 79, 0.5, 0.84), (6, 1.0, 81, 0.5, 0.88),
    (6, 1.5, 79, 0.5, 0.84), (6, 2.0, 76, 0.5, 0.84), (6, 2.5, 79, 0.5, 0.86),
    (6, 3.0, 81, 1.0, 0.94),
    (7, 0.0, 79, 0.5, 0.86), (7, 0.5, 81, 0.5, 0.88), (7, 1.0, 79, 0.5, 0.82),
    (7, 1.5, 76, 0.5, 0.80), (7, 2.0, 74, 1.0, 0.88), (7, 3.0, 76, 0.5, 0.82),
    (7, 3.5, 79, 0.5, 0.86),

    # ---- B (9–12 小节) 抬升：高音区更开阔的旋律
    (8, 0.0, 84, 1.0, 0.94), (8, 1.0, 81, 0.5, 0.84), (8, 1.5, 79, 0.5, 0.82),
    (8, 2.0, 81, 1.0, 0.90), (8, 3.0, 84, 0.5, 0.88), (8, 3.5, 81, 0.5, 0.82),
    (9, 0.0, 86, 1.0, 0.94), (9, 1.0, 84, 0.5, 0.86), (9, 1.5, 81, 0.5, 0.82),
    (9, 2.0, 79, 1.0, 0.88), (9, 3.0, 81, 0.5, 0.82), (9, 3.5, 79, 0.5, 0.80),
    (10, 0.0, 76, 0.5, 0.84), (10, 0.5, 79, 0.5, 0.82), (10, 1.0, 81, 0.5, 0.88),
    (10, 1.5, 79, 0.5, 0.82), (10, 2.0, 76, 1.0, 0.88), (10, 3.0, 74, 0.5, 0.82),
    (10, 3.5, 76, 0.5, 0.82),
    (11, 0.0, 72, 1.0, 0.86), (11, 1.0, 74, 0.5, 0.80), (11, 1.5, 76, 0.5, 0.82),
    (11, 2.0, 79, 1.0, 0.88), (11, 3.0, 81, 1.0, 0.94),

    # ---- A3 (13–16 小节) 主题回归 + G7 → C 的属七终止，尾音从 C 五声音阶起句
    (12, 0.0, 76, 0.5, 0.88), (12, 0.5, 79, 0.5, 0.84), (12, 1.0, 81, 1.0, 0.96),
    (12, 2.0, 79, 0.5, 0.86), (12, 2.5, 76, 0.5, 0.82), (12, 3.0, 74, 1.0, 0.90),
    (13, 0.0, 72, 1.0, 0.88), (13, 1.0, 76, 0.5, 0.84), (13, 1.5, 74, 0.5, 0.80),
    (13, 2.0, 72, 0.5, 0.82), (13, 2.5, 74, 0.5, 0.84), (13, 3.0, 76, 1.0, 0.92),
    (14, 0.0, 81, 0.5, 0.90), (14, 0.5, 79, 0.5, 0.84), (14, 1.0, 76, 1.0, 0.94),
    (14, 2.0, 79, 0.5, 0.86), (14, 2.5, 81, 0.5, 0.90), (14, 3.0, 84, 1.0, 0.98),
    (15, 0.0, 81, 0.5, 0.92), (15, 0.5, 79, 0.5, 0.86), (15, 1.0, 76, 0.5, 0.84),
    (15, 1.5, 74, 0.5, 0.82), (15, 2.0, 72, 1.25, 0.92), (15, 3.5, 74, 0.5, 0.76),
]

# 尤克里里/拨弦扫弦：八分音符位置上的 (位置, 方向, 力度, 余音系数)
# 读作 “D . D U . U D U” —— 正拍与后半拍交替，轻快有弹性
MENU_STRUM_PATTERN = [
    (0, "D", 0.80, 0.85),
    (2, "D", 0.72, 0.80),
    (3, "U", 0.55, 0.60),
    (5, "U", 0.56, 0.60),
    (6, "D", 0.80, 0.85),
    (7, "U", 0.60, 0.60),
]

# B 段改用的分解琶音：(八分位置, 和弦排列下标, 力度, 余音系数)；下标 None = 留白
MENU_ARP_PATTERN = [
    (0, 0, 0.82, 0.70),
    (1, 2, 0.58, 0.62),
    (2, 1, 0.62, 0.62),
    (3, 3, 0.74, 0.70),
    (4, 2, 0.60, 0.66),
    (5, None, 0.0, 0.0),
    (6, 1, 0.72, 0.66),
    (7, 2, 0.56, 0.60),
]

# 轻沙锤 16 分力度型（16 个十六分位置；正拍重音）
MENU_SHAKER_16 = [0.62, 0.22, 0.38, 0.24, 0.68, 0.22, 0.36, 0.28,
                  0.62, 0.24, 0.38, 0.24, 0.70, 0.24, 0.40, 0.46]
MENU_SHAKER_16_B = [0.48, 0.16, 0.30, 0.18, 0.54, 0.16, 0.28, 0.22,
                    0.48, 0.18, 0.30, 0.18, 0.56, 0.18, 0.34, 0.36]

# 轻拍手：正拍 2、4（beat 1.0 / 3.0），A 段与 A3 稍亮，B 段减弱
MENU_CLAP_BEATS = [(1.0, 0.60), (3.0, 0.66)]
MENU_CLAP_BEATS_B = [(1.0, 0.44), (3.0, 0.48)]

# 软底鼓：每小节 (拍位, 力度)
MENU_KICK_PATTERN = [(0.0, 0.92), (2.0, 0.64), (3.5, 0.42)]
MENU_KICK_PATTERN_B = [(0.0, 0.80), (2.0, 0.52), (3.5, 0.34)]


def _menu_approach_note(next_root: int) -> int:
    """贝斯在 3.5 拍走向下一小节根音的半音/全音级进接近音（保持在 C 大调音阶内）。"""
    for step in (1, 2, 3):
        cand = next_root - step
        if cand % 12 in _C_MAJOR_PCS:
            return cand
    return next_root - 1


def _menu_beat_to_sample(beats: float) -> int:
    return int(round(beats * 60.0 / MENU_BPM * MENU_SR))


def _build_strum(voicing: list[int], direction: str, sr: int, rng: np.random.Generator,
                 vel: float, ring: float) -> np.ndarray:
    """扫弦：下行低→高（11 ms 间隔），上行高→低（8 ms 间隔）。"""
    notes = list(voicing) if direction == "D" else list(reversed(voicing))
    step = (0.011 if direction == "D" else 0.008) * sr
    tilt = [0.80, 0.88, 0.95, 1.00] if direction == "D" else [1.00, 0.92, 0.85, 0.80]
    parts: list[tuple[int, np.ndarray]] = []
    end = 0
    for i, midi in enumerate(notes):
        off = int(round(i * step))
        note = synth_pluck(midi, sr, rng, vel=vel * tilt[min(i, len(tilt) - 1)],
                           ring=ring, bright=0.92)
        parts.append((off, note))
        end = max(end, off + len(note))
    out = np.zeros(end)
    for off, note in parts:
        out[off:off + len(note)] += note
    out /= float(np.max(np.abs(out))) + 1e-12
    return tail_fade(out, sr, 18.0)


def build_menu() -> tuple[np.ndarray, dict]:
    """合成主菜单 BGM，返回 (母带后浮点波形, 诊断信息)。"""
    sr = MENU_SR
    n = MENU_SAMPLES
    rng = np.random.default_rng(SEED_MENU)
    stems = {name: np.zeros(n, dtype=np.float64) for name in MENU_STEM_RMS_DB}

    # ------------------------------------------------------------------
    # 1) 木琴/马林巴主旋律 + 钟琴长音高八度叠奏
    # ------------------------------------------------------------------
    for bar, beat_in_bar, midi, dur_beats, vel in MENU_MELODY:
        beat_abs = bar * MENU_BEATS_PER_BAR + beat_in_bar
        start = _menu_beat_to_sample(beat_abs)
        ring_s = dur_beats * 60.0 / MENU_BPM
        note = synth_mallet(midi, ring_s, sr, rng, vel=vel, bright=1.0)
        place_wrap(stems["lead"], start, note)
        # 钟琴：只给一拍及以上的长音叠一个高八度（上限 G6，避免尖亮），很轻
        if dur_beats >= 1.0:
            g_midi = midi + 12 if midi + 12 <= 91 else midi
            gnote = synth_glock(g_midi, sr, rng, vel=0.58 * vel, damp=0.92)
            place_wrap(stems["glock"], start, gnote)

    # ------------------------------------------------------------------
    # 2) 尤克里里/拨弦：A / A2 / A3 扫弦，B 段分解琶音
    # ------------------------------------------------------------------
    for bar in range(MENU_BARS):
        chord = MENU_PROGRESSION[bar]
        bar_start_beat = bar * MENU_BEATS_PER_BAR
        if 8 <= bar < 12:
            # B 段：分解琶音，更通透
            voicing = MENU_VOICINGS[chord]
            for pos, idx, vel, ring in MENU_ARP_PATTERN:
                if idx is None:
                    continue
                start = _menu_beat_to_sample(bar_start_beat + pos * 0.5)
                note = synth_pluck(voicing[idx], sr, rng, vel=vel, ring=ring, bright=0.95)
                note /= float(np.max(np.abs(note))) + 1e-12
                place_wrap(stems["pluck"], start, note, gain=0.94)
        else:
            voicing = MENU_VOICINGS[chord]
            section_gain = 1.05 if bar >= 12 else 1.0
            for pos, direction, vel, ring in MENU_STRUM_PATTERN:
                start = _menu_beat_to_sample(bar_start_beat + pos * 0.5)
                strum = _build_strum(voicing, direction, sr, rng, vel=vel, ring=ring)
                place_wrap(stems["pluck"], start, strum, gain=section_gain)

    # ------------------------------------------------------------------
    # 3) 轻快贝斯：根音(0) – 根音(1.5) – 五度(2) – 级进接近音(3.5)
    # ------------------------------------------------------------------
    for bar in range(MENU_BARS):
        chord = MENU_PROGRESSION[bar]
        next_chord = MENU_PROGRESSION[(bar + 1) % MENU_BARS]
        root = MENU_BASS_ROOT[chord]
        fifth = MENU_BASS_FIFTH[chord]
        approach = _menu_approach_note(MENU_BASS_ROOT[next_chord])
        bar_start_beat = bar * MENU_BEATS_PER_BAR
        bass_events = [
            (0.0, root, 1.20, 0.95),
            (1.5, root, 0.42, 0.60),
            (2.0, fifth, 0.85, 0.80),
            (3.5, approach, 0.32, 0.58),
        ]
        for beat_in_bar, midi, dur_beats, vel in bass_events:
            start = _menu_beat_to_sample(bar_start_beat + beat_in_bar)
            note = synth_bass(midi, sr, dur_beats * 60.0 / MENU_BPM, rng, vel=vel)
            place_wrap(stems["bass"], start, note)

    # ------------------------------------------------------------------
    # 4) 打击：软底鼓 / 16 分沙锤 / 2·4 拍拍手 / 3-2 clave 木鱼点
    # ------------------------------------------------------------------
    for bar in range(MENU_BARS):
        bar_start_beat = bar * MENU_BEATS_PER_BAR
        in_b = 8 <= bar < 12

        # 软底鼓
        for beat_in_bar, vel in (MENU_KICK_PATTERN_B if in_b else MENU_KICK_PATTERN):
            start = _menu_beat_to_sample(bar_start_beat + beat_in_bar)
            place_wrap(stems["kick"], start, synth_kick(sr, vel=vel * 0.95), gain=0.9)

        # 16 分沙锤：正拍重音、反拍轻；每粒噪声独立生成（固定种子 → 可复现）
        shaker_pattern = MENU_SHAKER_16_B if in_b else MENU_SHAKER_16
        for i, vel in enumerate(shaker_pattern):
            start = _menu_beat_to_sample(bar_start_beat + i * 0.25)
            acc = (i % 4 == 0)
            place_wrap(stems["shaker"], start, synth_shaker(sr, rng, accent=acc), gain=vel * 0.95)

        # 拍手（第 2、4 拍）
        for beat_in_bar, vel in (MENU_CLAP_BEATS_B if in_b else MENU_CLAP_BEATS):
            start = _menu_beat_to_sample(bar_start_beat + beat_in_bar)
            # 极轻的“拍手 + 回弹”：主拍后 12 ms 再叠一个更轻的，更有人的味道
            clap = synth_clap(sr, rng)
            place_wrap(stems["clap"], start, clap, gain=vel)
            place_wrap(stems["clap"], start + int(0.012 * sr), synth_clap(sr, rng), gain=vel * 0.35)

        # 3-2 son clave 木鱼/响棒轻点：偶数小节 0 / 1.5 / 3.0；奇数小节 1.0 / 2.0
        if not in_b:
            clave = [(0.0, 0.55), (1.5, 0.50), (3.0, 0.60)] if bar % 2 == 0 else [(1.0, 0.60), (2.0, 0.50)]
            for beat_in_bar, vel in clave:
                start = _menu_beat_to_sample(bar_start_beat + beat_in_bar)
                place_wrap(stems["tick"], start, synth_tick(sr, rng), gain=vel)

    # ------------------------------------------------------------------
    # 5) 分轨 RMS 归一 → 混响送出 → 叠加 → 母带
    # ------------------------------------------------------------------
    report_stems = {}
    for name, target_db in MENU_STEM_RMS_DB.items():
        stems[name] = set_rms(stems[name], target_db)
        report_stems[name] = {"rms_db": rms_db(stems[name]), "peak_db": peak_db(stems[name])}

    # 混响只送一部分：主旋律/钟琴/拨弦/拍手/木鱼；贝斯、底鼓、沙锤保持干声
    send = (0.55 * stems["lead"] + 0.90 * stems["glock"] + 0.50 * stems["pluck"]
            + 0.32 * stems["clap"] + 0.22 * stems["tick"] + 0.08 * stems["bass"])
    ir = make_reverb_ir(rng, sr, tau=0.55, length_s=2.2, lo=250.0, hi=4200.0, predelay_s=0.018)
    wet = circular_convolve(send, ir)
    wet = set_rms(wet, MENU_REVERB_RMS_DB)
    report_stems["reverb"] = {"rms_db": rms_db(wet), "peak_db": peak_db(wet)}

    dry = sum(stems[name] for name in MENU_STEM_RMS_DB)
    mix = dry + wet
    mix = master_chain(mix, sr, MENU_TARGET_RMS_DB, MENU_CEILING_DB)

    info = {
        "track": "menu",
        "sr": sr,
        "samples": n,
        "bpm": MENU_BPM,
        "bars": MENU_BARS,
        "key": "C major pentatonic",
        "sections": MENU_SECTIONS,
        "stems": report_stems,
        "premaster_rms_db": rms_db(dry + wet),
        "target_rms_db": MENU_TARGET_RMS_DB,
        "ceiling_db": MENU_CEILING_DB,
    }
    return mix, info


# ============================================================================
# 正式对局 bgm_game.wav —— 60 BPM / A 小调五声音阶 / 12 小节（48 s）
# ============================================================================

GAME_SR = 32000
GAME_BPM = 60.0
GAME_BARS = 12
GAME_BEATS_PER_BAR = 4
GAME_BEAT_SAMPLES = int(round(GAME_SR * 60.0 / GAME_BPM))   # 32000 采样 = 1 s
GAME_SAMPLES = GAME_BARS * GAME_BEATS_PER_BAR * GAME_BEAT_SAMPLES  # 1_536_000 = 48 s
GAME_CHORD_DUR = 8.0    # 每个和弦 2 小节 = 8 s
GAME_CHORD_FADE = 2.0   # 相邻和弦等功率交叠 2 s（接缝落在交叠正中间）
GAME_CHORD_STARTS = [j * GAME_CHORD_DUR for j in range(6)]

# 6 个铺底和弦（每个 8 s）：(名字, MIDI 音列)。< 50 的根音进 bass 轨，其余进 pad 轨。
# Am9: A2 E3 A3 C4 E4 B4       Fmaj9: F2 F3 A3 C4 E4 G4
# Cmaj7: C2 C3 G3 B3 E4 G4     Em7:  E2 E3 G3 B3 D4 G4
# Dm9:  D2 D3 F3 A3 C4 E4      Am9:  回到开头
GAME_CHORDS = [
    ("Am9",   [45, 52, 57, 60, 64, 71]),
    ("Fmaj9", [41, 53, 57, 60, 64, 67]),
    ("Cmaj7", [36, 48, 55, 59, 64, 67]),
    ("Em7",   [40, 52, 55, 59, 62, 67]),
    ("Dm9",   [38, 50, 53, 57, 60, 64]),
    ("Am9",   [45, 52, 57, 60, 64, 71]),
]

# 卡林巴单音动机：全部在 A 小调五声音阶（A C D E G）内。
# 每条 = (全局拍位 0..48，1 拍 = 1 s，MIDI 音高, 力度, 余音系数)。
# 速度 60 BPM 下拍位 = 秒；每 2 小节（8 s）一个问/答短句，共 24 个音。
GAME_KALIMBA_MOTIF = [
    # 1–2 小节 · Am9：“E – A – G – E”（mi la sol mi）
    (1.00, 76, 0.62, 1.00),   # E5
    (2.50, 81, 0.72, 1.00),   # A5
    (4.50, 79, 0.58, 0.95),   # G5
    (6.00, 76, 0.66, 1.05),   # E5
    # 3–4 小节 · Fmaj9：“C – E – D – C”（do mi re do）
    (9.00, 72, 0.58, 1.00),   # C5
    (10.50, 76, 0.64, 0.95),  # E5
    (12.00, 74, 0.56, 0.95),  # D5
    (14.00, 72, 0.64, 1.15),  # C5
    # 5–6 小节 · Cmaj7：“E – G – A – G” 上行
    (17.00, 76, 0.60, 0.95),  # E5
    (18.50, 79, 0.66, 0.95),  # G5
    (20.50, 81, 0.70, 1.00),  # A5
    (22.00, 79, 0.58, 1.05),  # G5
    # 7–8 小节 · Em7：“D – E – G – D” 回落
    (25.00, 74, 0.58, 0.95),  # D5
    (26.50, 76, 0.62, 0.95),  # E5
    (28.50, 79, 0.64, 0.95),  # G5
    (30.00, 74, 0.60, 1.10),  # D5（留一个 7 音悬念，接到 Dm9）
    # 9–10 小节 · Dm9：“A – C – D – C” 稍亮
    (33.00, 69, 0.58, 1.00),  # A4
    (34.50, 72, 0.62, 1.00),  # C5
    (36.50, 74, 0.66, 0.95),  # D5
    (38.00, 72, 0.56, 1.05),  # C5
    # 11–12 小节 · Am9：“E – D – C – A” 落回主音
    (41.00, 76, 0.62, 1.00),  # E5
    (42.50, 74, 0.58, 0.95),  # D5
    (44.00, 72, 0.60, 1.05),  # C5
    (46.00, 69, 0.66, 1.35),  # A4（最长余音，尾巴自然绕回循环开头）
]

# 钟琴点缀（远处风铃）：(全局拍位=秒, MIDI, 力度)，只放在短句收尾处，6 个音
GAME_GLOCK_SPARKLES = [
    (7.50, 88, 0.55),    # E6  · 1–2 小节句尾
    (15.50, 84, 0.50),   # C6  · 3–4 小节句尾
    (23.50, 91, 0.48),   # G6  · 5–6 小节句尾
    (31.50, 88, 0.50),   # E6  · 7–8 小节句尾
    (39.50, 86, 0.52),   # D6  · 9–10 小节句尾
    (47.25, 88, 0.56),   # E6  · 11–12 小节句尾（余音绕回循环开头）
]


def build_pad_layers(notes: list[int], sr: int, dur_s: float, fade_s: float,
                     rng: np.random.Generator) -> tuple[np.ndarray, np.ndarray]:
    """合成一个和弦的铺底 + 低音根音层，带等功率首尾交叠窗（长度 = dur_s + fade_s）。

    事件起点 = 和弦起点 - fade_s/2。相邻和弦的窗口各占 sin/cos 曲线，
    交叠 2 s；首尾（loop seam）落在第 6 与第 1 个和弦交叠的正中间，
    两边的窗值都是 1/√2，能量连续，没有渐弱到 0 的“断口”。
    """
    length = dur_s + fade_s
    n = int(round(sr * length))
    t = np.arange(n) / sr
    w_in = 0.5 - 0.5 * np.cos(np.pi * np.clip(t / fade_s, 0.0, 1.0))
    w_out = 0.5 + 0.5 * np.cos(np.pi * np.clip((t - (length - fade_s)) / fade_s, 0.0, 1.0))
    window = np.sqrt(np.clip(w_in * w_out, 0.0, 1.0))
    pad = np.zeros(n)
    bass = np.zeros(n)

    for midi in notes:
        f0 = midi_to_hz(midi)
        if midi < 50:
            # 低音持续根音：两层微失谐正弦 + 少量泛音（温暖、没有嗡鸣感）
            for cents in (-2.5, 2.5):
                f = f0 * 2.0 ** (cents / 1200.0)
                ph = rng.uniform(0.0, TAU)
                lfo_rate = rng.uniform(0.05, 0.11)
                lfo = 1.0 + 0.10 * np.sin(TAU * lfo_rate * t + rng.uniform(0.0, TAU))
                bass += 0.5 * lfo * (
                    np.sin(TAU * f * t + ph)
                    + 0.30 * np.sin(TAU * 2.0 * f * t + 0.3)
                    + 0.08 * np.sin(TAU * 3.0 * f * t + 0.7)
                )
        else:
            # 铺底音：3 层轻微失谐（±4~5 cents）合唱，各带慢速幅度 LFO
            for cents in (-5.0, 0.0, 4.5):
                f = f0 * 2.0 ** (cents / 1200.0)
                ph = rng.uniform(0.0, TAU)
                lfo_rate = rng.uniform(0.045, 0.16)
                lfo = 1.0 + 0.16 * np.sin(TAU * lfo_rate * t + rng.uniform(0.0, TAU))
                wave = (
                    np.sin(TAU * f * t + ph)
                    + 0.34 * np.sin(TAU * 2.0 * f * t + 1.1)
                    + 0.13 * np.sin(TAU * 3.0 * f * t + 0.4)
                    + 0.05 * np.sin(TAU * 4.0 * f * t + 2.0)
                )
                pad += (0.6 / 3.0) * lfo * wave

    return pad * window, bass * window


def synth_air_bed(n: int, sr: int, rng: np.random.Generator) -> np.ndarray:
    """极轻的“潮汐空气”底噪：整段长度 FFT 带通噪声（严格周期）+ 每 4 s 一次的缓呼吸。

    这是曲中唯一的“脉冲”：没有鼓点，只有像海风/潮水一样每小节缓起缓落的一层空气，
    再加 8 s 周期的慢变化；因为周期 4 s / 8 s 都整除 48 s，循环处幅度严格连续。
    """
    t = np.arange(n) / sr
    wind = band_noise(rng, n, sr, 170.0, 850.0, order=1.4)        # 低而宽的风
    breeze = band_noise(rng, n, sr, 850.0, 2300.0, order=1.8)     # 很轻的高处空气
    swell = (0.5 + 0.5 * np.cos(TAU * (t - 1.35) / 4.0)) ** 1.5     # 每小节一次，峰值约在 1.35 s
    env = 0.32 + 0.68 * swell
    slow = 0.82 + 0.18 * np.cos(TAU * t / 8.0 + 0.7)                # 8 s 慢呼吸
    return (wind + 0.30 * breeze) * env * slow


def build_game() -> tuple[np.ndarray, dict]:
    """合成正式对局 BGM，返回 (母带后浮点波形, 诊断信息)。"""
    sr = GAME_SR
    n = GAME_SAMPLES
    rng = np.random.default_rng(SEED_GAME)

    # ------------------------------------------------------------------
    # 1) 铺底和弦 + 低音持续音：每个 8 s，事件提前 1 s 开始（2 s 等功率交叠）
    # ------------------------------------------------------------------
    pad = np.zeros(n, dtype=np.float64)
    bass = np.zeros(n, dtype=np.float64)
    for j, (_name, notes) in enumerate(GAME_CHORDS):
        start_s = GAME_CHORD_STARTS[j] - GAME_CHORD_FADE / 2.0   # = j*8 - 1
        p_layer, b_layer = build_pad_layers(notes, sr, GAME_CHORD_DUR, GAME_CHORD_FADE, rng)
        place_wrap(pad, int(round(start_s * sr)), p_layer)
        place_wrap(bass, int(round(start_s * sr)), b_layer)

    # 铺底整体低通到 ~1.4 kHz、去次声；低音层低通到 ~420 Hz（全部是循环 FFT）
    pad = circular_eq(pad, sr, hp=38.0, lp=1700.0, hp_order=2.0, lp_order=1.25)
    bass = circular_eq(bass, sr, hp=30.0, lp=420.0, hp_order=2.0, lp_order=1.25)

    # ------------------------------------------------------------------
    # 2) 稀疏的卡林巴单音动机 + 极轻的钟琴风铃点缀
    # ------------------------------------------------------------------
    kalimba = np.zeros(n, dtype=np.float64)
    for beat, midi, vel, ring in GAME_KALIMBA_MOTIF:
        start = int(round(beat * GAME_SR * 60.0 / GAME_BPM))
        note = synth_kalimba(midi, sr, rng, vel=vel, ring=ring)
        place_wrap(kalimba, start, note)

    glock = np.zeros(n, dtype=np.float64)
    for beat, midi, vel in GAME_GLOCK_SPARKLES:
        start = int(round(beat * GAME_SR * 60.0 / GAME_BPM))
        note = synth_glock(midi, sr, rng, vel=vel, damp=1.15)
        place_wrap(glock, start, note)
    glock = circular_eq(glock, sr, lp=6000.0, lp_order=1.5)

    # ------------------------------------------------------------------
    # 3) 潮汐空气底噪（整段周期）
    # ------------------------------------------------------------------
    air = synth_air_bed(n, sr, rng)

    # ------------------------------------------------------------------
    # 4) 分轨 RMS 归一 → 长混响送出 → 叠加 → 母带
    # ------------------------------------------------------------------
    stems = {"pad": pad, "bass": bass, "kalimba": kalimba, "glock": glock, "air": air}
    report_stems = {}
    for name, target_db in GAME_STEM_RMS_DB.items():
        stems[name] = set_rms(stems[name], target_db)
        report_stems[name] = {"rms_db": rms_db(stems[name]), "peak_db": peak_db(stems[name])}

    # 长而柔的混响：卡林巴/钟琴多送一点，铺底只带一点点，低音/空气全干
    send = 0.50 * stems["kalimba"] + 1.00 * stems["glock"] + 0.12 * stems["pad"]
    ir = make_reverb_ir(rng, sr, tau=0.85, length_s=3.0, lo=180.0, hi=2600.0, predelay_s=0.035)
    wet = circular_convolve(send, ir)
    wet = set_rms(wet, GAME_REVERB_RMS_DB)
    report_stems["reverb"] = {"rms_db": rms_db(wet), "peak_db": peak_db(wet)}

    mix = (stems["pad"] + stems["bass"] + stems["kalimba"] + stems["glock"]
           + stems["air"] + wet)
    premaster = mix.copy()
    mix = master_chain(mix, sr, GAME_TARGET_RMS_DB, GAME_CEILING_DB)

    info = {
        "track": "game",
        "sr": sr,
        "samples": n,
        "bpm": GAME_BPM,
        "bars": GAME_BARS,
        "key": "A minor pentatonic (relative minor of C major)",
        "chords": [name for name, _ in GAME_CHORDS],
        "stems": report_stems,
        "premaster_rms_db": rms_db(premaster),
        "target_rms_db": GAME_TARGET_RMS_DB,
        "ceiling_db": GAME_CEILING_DB,
    }
    return mix, info


# ============================================================================
# 校验：读回 WAV 检查格式/电平/接缝/频谱占比，以及可重复生成
# ============================================================================

TRACK_RULES = {
    "menu": {"min_dur": 24.0, "max_dur": 40.0, "rms_min": -18.0, "rms_max": -14.0,
             "peak_max": -2.0, "max_bytes": 4 * 1024 * 1024},
    "game": {"min_dur": 32.0, "max_dur": 56.0, "rms_min": -22.0, "rms_max": -18.0,
             "peak_max": -3.0, "max_bytes": 4 * 1024 * 1024},
}
# Godot 4.7.2 的 AudioStreamWAV 混音内部按 256 帧块解码；loop_end 不是 256 的整数倍时，
# 前向循环回绕处会越界读 1 帧（实测：接缝出现一个 OOB 垃圾采样）。两首曲子的总帧数都必须对齐。
LOOP_ALIGN_FRAMES = 256


def analyze_wav(path: Path) -> dict:
    """读回 16-bit WAV 并计算：时长/格式/峰值/RMS/削波/循环接缝/频段能量占比。"""
    with wave.open(str(path), "rb") as w:
        channels = w.getnchannels()
        sampwidth = w.getsampwidth()
        sr = w.getframerate()
        nframes = w.getnframes()
        raw = w.readframes(nframes)
    pcm = np.frombuffer(raw, dtype="<i2").astype(np.int32)
    x = pcm.astype(np.float64) / 32768.0
    n = len(x)

    # --- 电平 ---
    peak_lin = float(np.max(np.abs(x)))
    rms = rms_lin(x)
    clipped = int(np.sum(np.abs(pcm) >= 32767))       # 顶到 16-bit 上限的采样数（削波）

    # --- 循环接缝 ---
    seam_jump = abs(int(pcm[0]) - int(pcm[-1]))        # 首尾直接相邻时的采样跳变（LSB）
    diffs = np.abs(np.diff(pcm))
    max_adj = int(diffs.max())
    p99_adj = float(np.percentile(diffs, 99.0))
    med_adj = float(np.median(diffs))
    # 二阶差分（斜率是否连续）：接缝两侧各算一个
    d2_a = int(abs(int(pcm[1]) - 2 * int(pcm[0]) + int(pcm[-1])))
    d2_b = int(abs(int(pcm[0]) - 2 * int(pcm[-1]) + int(pcm[-2])))
    d2 = np.abs(np.diff(pcm.astype(np.int64), n=2))
    max_d2 = int(d2.max())
    p99_d2 = float(np.percentile(d2, 99.0))

    # --- 首尾 20 ms 的 RMS（检查循环处响度有没有突然台阶）---
    k = int(round(sr * 0.020))
    rms_head = lin_to_db(rms_lin(x[:k]))
    rms_tail = lin_to_db(rms_lin(x[-k:]))

    # --- 频段能量占比（只用 FFT 功率谱）---
    spec = np.abs(np.fft.rfft(x)) ** 2
    f = np.fft.rfftfreq(n, d=1.0 / sr)
    total = float(np.sum(spec)) + 1e-20
    low = float(np.sum(spec[f < 150.0])) / total
    lowmid = float(np.sum(spec[(f >= 150.0) & (f < 500.0)])) / total
    mid = float(np.sum(spec[(f >= 500.0) & (f < 2000.0)])) / total
    high = float(np.sum(spec[f >= 2000.0])) / total

    raw_bytes = path.read_bytes()
    return {
        "path": str(path),
        "bytes": len(raw_bytes),
        "sha256": hashlib.sha256(raw_bytes).hexdigest(),
        "pcm_sha256": hashlib.sha256(pcm.astype("<i2").tobytes()).hexdigest(),
        "channels": channels,
        "sampwidth": sampwidth,
        "sr": sr,
        "frames": n,
        "duration": nframes / float(sr),
        "peak_dbfs": lin_to_db(peak_lin),
        "rms_dbfs": lin_to_db(rms),
        "clipped_samples": clipped,
        "dc_offset": float(np.mean(x)),
        "seam_jump_lsb": seam_jump,
        "seam_jump_dbfs": lin_to_db(seam_jump / 32768.0) if seam_jump > 0 else -999.0,
        "seam_vs_max_adj": seam_jump / max_adj if max_adj else 0.0,
        "seam_vs_p99_adj": seam_jump / p99_adj if p99_adj else 0.0,
        "median_adj_lsb": med_adj,
        "max_adj_lsb": max_adj,
        "p99_adj_lsb": p99_adj,
        "seam_d2_lsb": max(d2_a, d2_b),
        "seam_d2_vs_p99": max(d2_a, d2_b) / p99_d2 if p99_d2 else 0.0,
        "max_d2_lsb": max_d2,
        "p99_d2_lsb": p99_d2,
        "rms_head_20ms_db": rms_head,
        "rms_tail_20ms_db": rms_tail,
        "band_low_pct": 100.0 * low,
        "band_lowmid_pct": 100.0 * lowmid,
        "band_mid_pct": 100.0 * mid,
        "band_high_pct": 100.0 * high,
    }


def check_track(kind: str, m: dict) -> list[str]:
    """按 TRACK_RULES 校验，返回失败原因列表（空 = 全部通过）。"""
    rule = TRACK_RULES[kind]
    fails: list[str] = []
    if m["channels"] != 1:
        fails.append(f"期望单声道，实得 {m['channels']} 声道")
    if m["sampwidth"] != 2:
        fails.append(f"期望 16-bit PCM，实得 {m['sampwidth'] * 8}-bit")
    if m["sr"] not in (44100, 32000):
        fails.append(f"采样率 {m['sr']} 不在 44100/32000 中")
    if not (rule["min_dur"] <= m["duration"] <= rule["max_dur"]):
        fails.append(f"时长 {m['duration']:.3f}s 不在 {rule['min_dur']}–{rule['max_dur']}s")
    if not (rule["rms_min"] <= m["rms_dbfs"] <= rule["rms_max"]):
        fails.append(f"RMS {m['rms_dbfs']:.2f} dBFS 不在 {rule['rms_min']}–{rule['rms_max']}")
    if m["peak_dbfs"] > rule["peak_max"] + 1e-6:
        fails.append(f"峰值 {m['peak_dbfs']:.2f} dBFS 超过 {rule['peak_max']}")
    if m["clipped_samples"] > 0:
        fails.append(f"有 {m['clipped_samples']} 个采样顶到 16-bit 上限（削波）")
    if m["bytes"] > rule["max_bytes"]:
        fails.append(f"文件 {m['bytes']} 字节超过 {rule['max_bytes']}（4 MB）")
    if m["frames"] % LOOP_ALIGN_FRAMES != 0:
        fails.append(f"总帧数 {m['frames']} 不是 {LOOP_ALIGN_FRAMES} 的整数倍"
                     f"（Godot 4.7.2 WAV 前向循环回绕会读 1 帧越界垃圾数据）")
    # 接缝：首尾跳变不能是“离群点”——必须小于全曲最大相邻差，且不超过 99 分位的 1.5 倍；
    # 二阶差分同理。正常周期性合成下这个值通常是 0 或个位数 LSB。
    if m["seam_vs_max_adj"] >= 1.0:
        fails.append(f"接缝跳变 {m['seam_jump_lsb']} LSB ≥ 全曲最大相邻差 {m['max_adj_lsb']} LSB")
    if m["seam_vs_p99_adj"] > 1.5:
        fails.append(f"接缝跳变 {m['seam_jump_lsb']} LSB > 1.5×p99 相邻差 {m['p99_adj_lsb']:.1f} LSB")
    if m["seam_d2_vs_p99"] > 1.5:
        fails.append(f"接缝二阶差分 {m['seam_d2_lsb']} LSB > 1.5×p99 二阶差分 {m['p99_d2_lsb']:.1f} LSB")
    if abs(m["dc_offset"]) > 1e-3:
        fails.append(f"直流偏移 {m['dc_offset']:.5f} 过大")
    return fails


def print_report(kind: str, m: dict) -> None:
    print(f"\n[{kind}] {m['path']}")
    print(f"  格式      : {m['sr']} Hz · {m['channels']} 声道 · {m['sampwidth'] * 8}-bit PCM · "
          f"{m['frames']} 帧 · {m['duration']:.3f} s · {m['bytes']} 字节 ({m['bytes'] / 1048576:.2f} MiB)")
    print(f"  循环对齐  : {m['frames']} % {LOOP_ALIGN_FRAMES} = {m['frames'] % LOOP_ALIGN_FRAMES} "
          f"({m['frames'] // LOOP_ALIGN_FRAMES} 个 256 帧块)")
    print(f"  电平      : RMS {m['rms_dbfs']:.2f} dBFS · 峰值 {m['peak_dbfs']:.2f} dBFS · "
          f"削波采样 {m['clipped_samples']} · DC {m['dc_offset']:+.6f}")
    print(f"  循环接缝  : |x[0]-x[-1]| = {m['seam_jump_lsb']} LSB ({m['seam_jump_dbfs']:.1f} dBFS) · "
          f"全曲相邻差 p99={m['p99_adj_lsb']:.1f} / max={m['max_adj_lsb']} LSB → "
          f"seam/p99={m['seam_vs_p99_adj']:.3f} · seam/max={m['seam_vs_max_adj']:.3f}")
    print(f"            接缝二阶差分 {m['seam_d2_lsb']} LSB · 全曲二阶差 p99={m['p99_d2_lsb']:.1f} / max={m['max_d2_lsb']} LSB "
          f"→ seam/p99={m['seam_d2_vs_p99']:.3f}")
    print(f"            首 20 ms RMS {m['rms_head_20ms_db']:.2f} dBFS ↔ 尾 20 ms RMS {m['rms_tail_20ms_db']:.2f} dBFS")
    print(f"  频段能量  : <150Hz {m['band_low_pct']:.1f}% · 150–500Hz {m['band_lowmid_pct']:.1f}% · "
          f"500–2k {m['band_mid_pct']:.1f}% · >2k {m['band_high_pct']:.1f}%")
    print(f"  sha256    : {m['sha256']}")


def analyze_built(mix: np.ndarray, info: dict) -> dict:
    """对内存中的母带波形做与读回 WAV 一致的统计（用于确定性检查）。"""
    pcm = to_pcm16(mix)
    x = pcm.astype(np.float64) / 32768.0
    return {
        "frames": len(pcm),
        "peak": float(np.max(np.abs(x))),
        "rms": rms_lin(x),
        "sha256": hashlib.sha256(pcm.tobytes()).hexdigest(),
        "stems": info["stems"],
        "premaster_rms_db": info["premaster_rms_db"],
        "info": info,
    }


def print_stems(info: dict) -> None:
    print(f"  [{info['track']}] 分轨（母带前整段 RMS/峰值，dBFS）：")
    for name, st in info["stems"].items():
        print(f"      {name:<7} RMS {st['rms_db']:7.2f} · peak {st['peak_db']:7.2f}")


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="《矢量群岛》第十二阶段两首 BGM 离线合成器")
    parser.add_argument("--check", action="store_true",
                        help="生成后复查：读回 WAV 校验格式/电平/接缝，并重复合成验证字节级确定性")
    parser.add_argument("--no-write", action="store_true", help="只合成并校验，不写文件")
    args = parser.parse_args(argv)

    AUDIO_DIR.mkdir(parents=True, exist_ok=True)
    print("合成主菜单 BGM（108 BPM，16 小节，C 大调五声音阶）…")
    menu_mix, menu_info = build_menu()
    print("合成对局 BGM（60 BPM 呼吸感，12 小节，A 小调五声音阶）…")
    game_mix, game_info = build_game()

    if not args.no_write:
        write_wav(MENU_PATH, menu_mix, MENU_SR)
        write_wav(GAME_PATH, game_mix, GAME_SR)
        print(f"已写出：{MENU_PATH}")
        print(f"已写出：{GAME_PATH}")

    ok = True
    if args.no_write:
        print("\n[--no-write] 未写文件，仅打印内存统计：")
        for name, mix, info in (("menu", menu_mix, menu_info), ("game", game_mix, game_info)):
            b = analyze_built(mix, info)
            print(f"[{name}] {len(mix) / (MENU_SR if name == 'menu' else GAME_SR):.3f} s · "
                  f"RMS {lin_to_db(b['rms']):.2f} dBFS · peak {lin_to_db(b['peak']):.2f} dBFS · "
                  f"sha256 {b['sha256']}")
            print_stems(info)
        return 0

    menu_m = analyze_wav(MENU_PATH)
    game_m = analyze_wav(GAME_PATH)
    print_report("menu", menu_m)
    print_report("game", game_m)

    if args.check:
        print("\n—— --check 详细复查 ——")
        print_stems(menu_info)
        print_stems(game_info)

        # 1) 规则校验
        fail_msgs: list[str] = []
        for kind, m in (("menu", menu_m), ("game", game_m)):
            for msg in check_track(kind, m):
                fail_msgs.append(f"[{kind}] {msg}")
        if game_m["rms_dbfs"] > menu_m["rms_dbfs"] - 2.0:
            fail_msgs.append(f"对局 RMS ({game_m['rms_dbfs']:.2f}) 没有明显低于主菜单 ({menu_m['rms_dbfs']:.2f})")

        # 2) 确定性：重新独立合成一遍，比较 PCM 字节与文件 sha256
        print("\n确定性：重新独立合成并比较字节…")
        menu_mix2, _ = build_menu()
        game_mix2, _ = build_game()
        for kind, mix_a, mix_b, m in (("menu", menu_mix, menu_mix2, menu_m),
                                      ("game", game_mix, game_mix2, game_m)):
            h2 = hashlib.sha256(pcm16_bytes(mix_b)).hexdigest()
            same_mem = bool(np.array_equal(to_pcm16(mix_a), to_pcm16(mix_b)))
            same_file = h2 == m["pcm_sha256"]
            print(f"  [{kind}] 内存 PCM 完全一致={same_mem} · 写盘 PCM sha256 一致={same_file} · PCM {h2}")
            print(f"          WAV 文件 sha256（含 44 字节 RIFF 头）: {m['sha256']}")
            if not (same_mem and same_file):
                fail_msgs.append(f"[{kind}] 两次合成结果不一致（非确定性）")

        if fail_msgs:
            print("\n结果：FAIL")
            for msg in fail_msgs:
                print("  ✗ " + msg)
            return 1
        print("\n结果：全部 PASS ✓  （格式/时长/电平/峰值/无削波/循环接缝/确定性）")
    else:
        # 非 --check 也跑一遍基本规则，失败时给出非零退出码
        fail_msgs = []
        for kind, m in (("menu", menu_m), ("game", game_m)):
            fail_msgs += [f"[{kind}] {msg}" for msg in check_track(kind, m)]
        if fail_msgs:
            print("\n结果：FAIL")
            for msg in fail_msgs:
                print("  ✗ " + msg)
            return 1
        print("\n基本校验 PASS ✓（加 --check 可看分轨、频段与确定性复查）")
    return 0


if __name__ == "__main__":
    sys.exit(main())

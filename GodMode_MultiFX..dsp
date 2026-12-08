declare name "DreamCombo_FX";
declare vendor "CustomDSP";
declare version "2.1";

import("stdfaust.lib");

// =========================================================================
// 1. СТРУКТУРИРОВАННЫЙ ИНТЕРФЕЙС (КРУТИЛКИ + СЛАЙДЕРЫ)
// =========================================================================

// --- Глобальный BPM (Слайдер) ---
bpm = hslider("v:DreamCombo_FX/h:[0]Master/[0]BPM", 120, 40, 240, 1) : si.smoo;

// --- СЕКЦИЯ 1: ЖЁВАНАЯ ПЛАСТИНКА + CRUSHER (Крутилка + Слайдер Mix) ---
tapeWear = hslider("v:DreamCombo_FX/h:[1]Chewed Tape & Crush/[0]Warp+Crush+Tone [style:knob]", 0.0, 0.0, 1.0, 0.01) : si.smoo;
tapeMix  = hslider("v:DreamCombo_FX/h:[1]Chewed Tape & Crush/[1]Mix", 0.0, 0.0, 1.0, 0.01) : si.smoo;

// --- СЕКЦИЯ 2: РЕВЕРС И ДРОБЛЕНИЕ (Кнопки + Меню + Слайдер Mix) ---
freeze   = checkbox("v:DreamCombo_FX/h:[2]Reverse & Stutter/[0]Freeze");
revMode  = checkbox("v:DreamCombo_FX/h:[2]Reverse & Stutter/[1]Reverse");
stutDiv  = nentry("v:DreamCombo_FX/h:[2]Reverse & Stutter/[2]Stutter Grid [style:menu{'Off':0;'1/4':1;'1/8':2;'1/16':4;'1/32':8}]", 0, 0, 8, 1);
sampMix  = hslider("v:DreamCombo_FX/h:[2]Reverse & Stutter/[3]Mix", 1.0, 0.0, 1.0, 0.01) : si.smoo;

// --- СЕКЦИЯ 3: ДИЛЕЙ ПО BPM + ДРЕВЕСНОЕ ЭХО (Крутилки эффектов + Слайдеры Mix) ---
delDiv   = nentry("v:DreamCombo_FX/h:[3]BPM & Wood Delay/[0]BPM Grid [style:menu{'1/4':1.0;'1/8':0.5;'1/8 Dot':0.75;'1/16':0.25;'1/8 Trip':0.3333}]", 0.75, 0.25, 1.0, 0.0001);
delFb    = hslider("v:DreamCombo_FX/h:[3]BPM & Wood Delay/[1]BPM Feedback [style:knob]", 0.45, 0.0, 0.9, 0.01) : si.smoo;
delMix   = hslider("v:DreamCombo_FX/h:[3]BPM & Wood Delay/[2]BPM Mix", 0.35, 0.0, 1.0, 0.01) : si.smoo;

woodAmt  = hslider("v:DreamCombo_FX/h:[3]BPM & Wood Delay/[3]Wood Echo [style:knob]", 0.3, 0.0, 1.0, 0.01) : si.smoo;
woodMix  = hslider("v:DreamCombo_FX/h:[3]BPM & Wood Delay/[4]Wood Mix", 0.25, 0.0, 1.0, 0.01) : si.smoo;

// --- СЕКЦИЯ 4: ROOM -> CRYSTAL -> DREAM REVERB (Крутилки + Слайдер Mix) ---
dreamMorph = hslider("v:DreamCombo_FX/h:[4]Room - Crystal - Dream/[0]Room>Cryst>Dream [style:knob]", 0.5, 0.0, 1.0, 0.01) : si.smoo;
revSize    = hslider("v:DreamCombo_FX/h:[4]Room - Crystal - Dream/[1]Space Size [style:knob]", 0.75, 0.1, 1.0, 0.01) : si.smoo;
revMix     = hslider("v:DreamCombo_FX/h:[4]Room - Crystal - Dream/[2]Mix", 0.45, 0.0, 1.0, 0.01) : si.smoo;


// =========================================================================
// 2. DSP МОДУЛИ
// =========================================================================

// --- МОДУЛЬ 1: Жёваная пластинка (Wow/Flutter + SampleRate Crusher + LoFi Filter) ---
chewedTape(x) = x * (1.0 - tapeMix) + wet * tapeMix
with {
    wow = os.osc(0.6 + tapeWear * 1.5) * (tapeWear * 12.0);
    flutter = os.osc(6.5 + tapeWear * 8.0) * no.lfnoise(4.0) * (tapeWear * 4.5);
    modSamples = max(1.0, (15.0 + wow + flutter) * ma.SR / 1000.0);
    warped = x : de.fdelay(4096, modSamples);

    sRate = 48000.0 - (tapeWear * 45500.0);
    downsampled = warped : ba.sAndH(os.lf_imptrain(sRate));
    bits = 16.0 - (tapeWear * 11.0);
    steps = pow(2.0, bits);
    crushed = floor(downsampled * steps + 0.5) / steps;

    hpFreq = 40.0 + tapeWear * 320.0;
    lpFreq = 18000.0 - tapeWear * 14500.0;
    wet = crushed : fi.highpass(1, hpFreq) : fi.lowpass(2, lpFreq);
};

// --- МОДУЛЬ 2: Reverse Looper + BPM Stutter (Дробление) ---
reverseStutter(x) = x * (1.0 - sampMix) + wet * sampMix
with {
    beatSamples = max(1024, int((60.0 / bpm) * ma.SR * 4.0));
    maxBuf = 192000;

    wIdx = (+(1 - int(freeze)) : %(beatSamples)) ~ _;

    dir = select2(revMode, 1, -1);
    rIdxRaw = (+(dir) : %(beatSamples)) ~ _;
    rIdx = select2(rIdxRaw < 0, rIdxRaw, rIdxRaw + beatSamples);

    useBuf = max(freeze, revMode);
    loopSig = rwtable(maxBuf, 0.0, int(wIdx), x, int(rIdx));
    baseSig = select2(useBuf, x, loopSig);

    stutFreq = (bpm / 60.0) * stutDiv;
    gateWave = select2(stutDiv > 0, 1.0, (os.lf_squarewave(stutFreq) > 0.0));
    smoothGate = gateWave : si.smooth(ba.tau2pole(0.005));

    wet = baseSig * smoothGate;
};

// --- МОДУЛЬ 3A: Синхронизированный по BPM Delay ---
bpmDelay(x) = x * (1.0 - delMix) + wet * delMix
with {
    maxDel = 192000;
    delSamples = max(1.0, ((60.0 / bpm) * delDiv) * ma.SR);
    wet = x : (+ : de.fdelay(maxDel, delSamples)) ~ *(delFb);
};

// --- МОДУЛЬ 3B: Древесное эхо (Wood Echo - короткий резонансный корпус) ---
woodEcho(x) = x * (1.0 - woodMix) + wet * woodMix
with {
    maxWood = 16384;
    woodTime = (18.0 + woodAmt * 37.0) * ma.SR / 1000.0;
    woodFb = 0.35 + woodAmt * 0.45;
    woodFilter = fi.bandpass(2, 550.0 + woodAmt * 350.0, 1600.0);
    wet = x : (+ : de.fdelay(maxWood, woodTime) : woodFilter) ~ *(woodFb);
};

// --- МОДУЛЬ 4: Комбо-ревербератор (Room -> Crystal -> Dream) ---
dreamCrystalRoom(xL, xR) = outL, outR
with {
    crystalGain = max(0.0, 1.0 - abs(dreamMorph - 0.5) * 2.2) * 0.75;
    dreamAmt    = max(0.0, (dreamMorph - 0.35) / 0.65);

    pitchUp = ef.transpose(2048, 512, 12.0);
    shimmerL = xL + pitchUp(xL) * crystalGain;
    shimmerR = xR + pitchUp(xR) * crystalGain;

    dreamLFO = os.osc(0.35 + dreamAmt * 0.6) * (dreamAmt * 18.0);
    dreamModSamples = max(1.0, (25.0 + dreamLFO) * ma.SR / 1000.0);
    
    dreamInL = shimmerL : de.fdelay(8192, dreamModSamples) : fi.lowpass(2, 14000.0 - dreamAmt * 10500.0);
    dreamInR = shimmerR : de.fdelay(8192, dreamModSamples * 1.07) : fi.lowpass(2, 14000.0 - dreamAmt * 10500.0);

    t60 = 0.6 + (revSize * 4.5) + (dreamAmt * 9.0);
    dampFreq = 8500.0 - (dreamAmt * 5500.0);
    
    revOut = (dreamInL, dreamInR) : re.zita_rev1_stereo(15, 200, dampFreq, t60, t60 * 0.85, 48000);
    
    wetL = revOut : ba.selector(0, 2);
    wetR = revOut : ba.selector(1, 2);

    outL = xL * (1.0 - revMix) + wetL * revMix;
    outR = xR * (1.0 - revMix) + wetR * revMix;
};


// =========================================================================
// 3. ОБЩАЯ ЦЕПЬ ОБРАБОТКИ
// =========================================================================
monoChain = chewedTape : reverseStutter : bpmDelay : woodEcho;
process   = (monoChain, monoChain) : dreamCrystalRoom;

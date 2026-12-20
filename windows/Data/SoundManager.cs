using System.Runtime.InteropServices;
using System.Threading;

namespace AcidSolitaire.Data;

public enum SoundEffect
{
    Tick, Draw, Land, Foundation, Recycle, NewGame, Win, Lose, Firework, Hint,
}

/// <summary>
/// Plays the original sound effects at the global volume chosen in Settings.
///
/// Every sound is read into memory once; a small mixer on its own thread adds up whatever is playing and
/// feeds it to Windows' standard audio output (winmm). Playing a sound just adds it to the mix, so the UI
/// thread never waits on audio — the previous MediaPlayer-per-sound approach did, and made moves sluggish.
/// </summary>
public sealed class SoundManager
{
    private static readonly Dictionary<SoundEffect, string> Files = new()
    {
        // Matched against a recording of the original. A card move is three tones: the high tick when you touch it,
        // the low plink as it lifts, then an echoing plink as it lands (the brighter one on a foundation).
        // Dealing from the stock is the low plink alone; a new deal is the start riff alone.
        [SoundEffect.Tick] = "tapplinktrimmed",
        [SoundEffect.Hint] = "reversetapplinkecho",
        [SoundEffect.Draw] = "tapplinklow",
        [SoundEffect.Land] = "tapplinkechoattenuated",
        [SoundEffect.Foundation] = "homeplinkecho16bit44khztrimmed",
        [SoundEffect.Recycle] = "tapreverseechorecycle_tuned",
        [SoundEffect.NewGame] = "startriff_tuned",
        [SoundEffect.Win] = "winsong2_tuned",
        [SoundEffect.Lose] = "losesongquicktweaked_tuned",
        [SoundEffect.Firework] = "fireworksexplosion",
    };

    private const int Rate = 44100;
    private const int Channels = 2;
    private const int FramesPerBuffer = 735;          // ~17 ms
    private const int BufferCount = 3;
    private const int MaxVoices = 32;

    private sealed class Voice
    {
        public required short[] Data;
        public int Pos;
        public float Volume;
    }

    private readonly Dictionary<SoundEffect, short[]> _clips = new();
    private readonly List<Voice> _voices = new();
    private readonly object _lock = new();
    private readonly Func<double> _volume;

    public SoundManager(Func<double> volume)
    {
        _volume = volume;
        var dir = Path.Combine(AppContext.BaseDirectory, "Assets", "Sounds");
        foreach (var (effect, name) in Files)
        {
            var path = Path.Combine(dir, name + ".wav");
            if (File.Exists(path) && ReadWav(path) is short[] pcm) _clips[effect] = pcm;
        }
        new Thread(MixLoop) { IsBackground = true, Name = "AcidSolitaire audio", Priority = ThreadPriority.AboveNormal }.Start();
    }

    public async void PlayAfter(SoundEffect effect, int milliseconds)
    {
        await Task.Delay(milliseconds);
        Play(effect);
    }

    public void Play(SoundEffect effect, double volumeScale = 1)
    {
        float v = (float)(_volume() * volumeScale);
        if (v <= 0.001f || !_clips.TryGetValue(effect, out var data)) return;
        lock (_lock)
        {
            if (_voices.Count >= MaxVoices) _voices.RemoveAt(0);
            _voices.Add(new Voice { Data = data, Volume = v });
        }
    }

    // ------------------------------------------------------------ mixing

    private int[] _acc = Array.Empty<int>();

    private void Mix(short[] outBuf)
    {
        if (_acc.Length != outBuf.Length) _acc = new int[outBuf.Length];
        var acc = _acc;
        Array.Clear(acc);
        lock (_lock)
        {
            for (int vi = _voices.Count - 1; vi >= 0; vi--)
            {
                var v = _voices[vi];
                int n = Math.Min(acc.Length, v.Data.Length - v.Pos);
                int gain = (int)(v.Volume * 1024);
                for (int i = 0; i < n; i++) acc[i] += (v.Data[v.Pos + i] * gain) >> 10;
                v.Pos += n;
                if (v.Pos >= v.Data.Length) _voices.RemoveAt(vi);
            }
        }
        for (int i = 0; i < acc.Length; i++) outBuf[i] = (short)Math.Clamp(acc[i], short.MinValue, short.MaxValue);
    }

    private void MixLoop()
    {
        // Audio must never take the game down: if the device can't be opened or goes away, stay silent.
        try { RunMixer(); } catch { }
    }

    private void RunMixer()
    {
        var fmt = new WaveFormatEx
        {
            wFormatTag = 1, nChannels = Channels, nSamplesPerSec = Rate, wBitsPerSample = 16,
            nBlockAlign = Channels * 2, nAvgBytesPerSec = Rate * Channels * 2, cbSize = 0,
        };
        using var ready = new AutoResetEvent(false);
        if (waveOutOpen(out var device, WaveMapper, ref fmt, ready.SafeWaitHandle.DangerousGetHandle(), IntPtr.Zero, CallbackEvent) != 0)
            return;   // no audio device: stay silent

        int samples = FramesPerBuffer * Channels;
        int bytes = samples * 2;
        int hdrSize = Marshal.SizeOf<WaveHdr>();
        int flagsOffset = (int)Marshal.OffsetOf<WaveHdr>(nameof(WaveHdr.dwFlags));
        var headers = new IntPtr[BufferCount];
        var data = new IntPtr[BufferCount];
        var pcm = new short[samples];
        for (int b = 0; b < BufferCount; b++)
        {
            data[b] = Marshal.AllocHGlobal(bytes);
            headers[b] = Marshal.AllocHGlobal(hdrSize);
            Marshal.StructureToPtr(new WaveHdr { lpData = data[b], dwBufferLength = (uint)bytes }, headers[b], false);
            waveOutPrepareHeader(device, headers[b], (uint)hdrSize);
            Marshal.WriteInt32(headers[b], flagsOffset, Marshal.ReadInt32(headers[b], flagsOffset) | WhdrDone);
        }

        while (true)
        {
            for (int b = 0; b < BufferCount; b++)
            {
                if ((Marshal.ReadInt32(headers[b], flagsOffset) & WhdrDone) == 0) continue;
                Mix(pcm);
                Marshal.Copy(pcm, 0, data[b], samples);
                waveOutWrite(device, headers[b], (uint)hdrSize);
            }
            ready.WaitOne(20);
        }
    }

    /// <summary>Reads a 16-bit PCM .wav file as interleaved stereo samples.</summary>
    private static short[]? ReadWav(string path)
    {
        try
        {
            using var r = new BinaryReader(File.OpenRead(path));
            if (new string(r.ReadChars(4)) != "RIFF") return null;
            r.ReadInt32();
            if (new string(r.ReadChars(4)) != "WAVE") return null;
            int channels = 2, bits = 16;
            while (r.BaseStream.Position < r.BaseStream.Length - 8)
            {
                string id = new string(r.ReadChars(4));
                int size = r.ReadInt32();
                long next = r.BaseStream.Position + size + (size & 1);
                if (id == "fmt ")
                {
                    r.ReadInt16();
                    channels = r.ReadInt16();
                    r.ReadInt32(); r.ReadInt32(); r.ReadInt16();
                    bits = r.ReadInt16();
                }
                else if (id == "data")
                {
                    if (bits != 16) return null;
                    var raw = r.ReadBytes(size);
                    var mono = new short[raw.Length / 2];
                    Buffer.BlockCopy(raw, 0, mono, 0, mono.Length * 2);
                    if (channels == 2) return mono;
                    var stereo = new short[mono.Length * 2];
                    for (int i = 0; i < mono.Length; i++) { stereo[2 * i] = mono[i]; stereo[2 * i + 1] = mono[i]; }
                    return stereo;
                }
                r.BaseStream.Position = next;
            }
        }
        catch { }
        return null;
    }

    // ------------------------------------------------------------ winmm

    private const uint WaveMapper = 0xFFFFFFFF;
    private const uint CallbackEvent = 0x00050000;
    private const int WhdrDone = 0x00000001;

    [StructLayout(LayoutKind.Sequential)]
    private struct WaveFormatEx
    {
        public short wFormatTag;
        public short nChannels;
        public int nSamplesPerSec;
        public int nAvgBytesPerSec;
        public short nBlockAlign;
        public short wBitsPerSample;
        public short cbSize;
    }

    [StructLayout(LayoutKind.Sequential)]
    private struct WaveHdr
    {
        public IntPtr lpData;
        public uint dwBufferLength;
        public uint dwBytesRecorded;
        public IntPtr dwUser;
        public int dwFlags;
        public uint dwLoops;
        public IntPtr lpNext;
        public IntPtr reserved;
    }

    [DllImport("winmm.dll")]
    private static extern int waveOutOpen(out IntPtr hWaveOut, uint deviceId, ref WaveFormatEx format, IntPtr callback, IntPtr instance, uint flags);

    [DllImport("winmm.dll")]
    private static extern int waveOutPrepareHeader(IntPtr hWaveOut, IntPtr header, uint size);

    [DllImport("winmm.dll")]
    private static extern int waveOutWrite(IntPtr hWaveOut, IntPtr header, uint size);
}

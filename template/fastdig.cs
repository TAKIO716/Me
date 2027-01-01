//MCCScript 1.0

MCC.LoadBot(new FastDig());

//MCCScript Extensions

// Mukul block di arah pandang tiap tick (20x/detik) tanpa menunggu konfirmasi server.
// Hanya untuk pickaxe yang membuat block pecah instant.
public class FastDig : ChatBot
{
    const double Jangkauan = 4.5;
    const int PukulPerTick = 1;   // 1 = batas client Java. Makin besar makin rawan kick
    const int LewatiTick = 4;     // block yang baru dipukul dilewati dulu supaya maju ke belakangnya
    const int JedaAwalTick = 160; // 8 detik setelah masuk / pindah dunia (menunggu /login dan /move)

    private readonly Dictionary<Location, long> dilewati = new();
    private long tick = 0;
    private List<Location> garisPandang = new();
    private readonly Dictionary<Location, long> pukulanLangsung = new();
    private long mulaiPada = JedaAwalTick;

    public override void Initialize()
    {
        if (!GetTerrainEnabled())
        {
            LogToConsole("TerrainAndMovements harus true");
            UnloadBot();
            return;
        }
        LogToConsole("FastDig aktif, mulai dalam 8 detik");
    }

    public override void AfterGameJoined() { Tunda(); }
    public override void OnRespawn() { Tunda(); }

    private void Tunda()
    {
        mulaiPada = tick + JedaAwalTick;
        dilewati.Clear();
        pukulanLangsung.Clear();
        garisPandang.Clear();
    }

    public override void Update()
    {
        tick++;
        if (tick < mulaiPada) return;

        Location mata = GetCurrentLocation().EyesLocation();
        Location arah = MathHelper.GetRotationVector(GetYaw(), GetPitch());

        // semua posisi block yang dilewati garis pandang, dari yang terdekat
        List<Location> garis = new();
        for (double jarak = 0.3; jarak <= Jangkauan; jarak += 0.1)
        {
            Location posisi = (mata + arah * jarak).ToFloor();
            if (garis.Count == 0 || !garis[garis.Count - 1].Equals(posisi)) garis.Add(posisi);
        }

        garisPandang = garis;

        int terpukul = 0;
        bool adaBlock = false;
        foreach (Location posisi in garis)
        {
            if (GetWorld().GetBlock(posisi).Type == Material.Air) continue;
            adaBlock = true;
            if (dilewati.TryGetValue(posisi, out long sampai) && sampai > tick) continue;
            Pukul(posisi);
            if (++terpukul >= PukulPerTick) return;
        }

        // hanya terlihat udara: client bisa saja belum diberi tahu block sudah muncul lagi
        if (!adaBlock)
            foreach (Location posisi in garis)
                Pukul(posisi);
    }

    private void Pukul(Location posisi)
    {
        // durasi sangat kecil = hanya kirim "mulai break" (instant break)
        DigBlock(posisi, Direction.Down, swingArms: true, lookAtBlock: false, duration: 0.001);
        dilewati[posisi] = tick + LewatiTick;
    }

    public override void OnBlockChange(Location location, Block block)
    {
        // block muncul lagi -> langsung boleh dipukul
        if (block.Type == Material.Air) return;
        Location posisi = location.ToFloor();
        dilewati.Remove(posisi);

        // langsung pukul tanpa menunggu tick berikutnya (maksimal sekali per tick per posisi)
        if (tick < mulaiPada || !garisPandang.Contains(posisi)) return;
        if (pukulanLangsung.TryGetValue(posisi, out long terakhir) && terakhir == tick) return;
        pukulanLangsung[posisi] = tick;
        Pukul(posisi);
    }
}

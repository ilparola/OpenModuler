#include "link/link.h"
#include <cmath>
#include <cstring>
#include "store/setlist_store.h"

namespace om::link
{
namespace
{
constexpr uint8_t kHeader[] = {0x7D, 0x4F, 0x4D};  // ID non commerciale + "OM"

// ---- scrittura e lettura dei dati (little-endian, testi con 1 byte di lunghezza)
struct Writer
{
    uint8_t* p;
    size_t   n   = 0;
    bool     ovf = false;
    void     u8(uint32_t v)
    {
        if(n >= size_t(kMaxPayload))
        {
            ovf = true;
            return;
        }
        p[n++] = uint8_t(v);
    }
    void u16(uint32_t v)
    {
        u8(v);
        u8(v >> 8);
    }
    void f32(float v)
    {
        uint32_t b;
        memcpy(&b, &v, 4);
        for(int i = 0; i < 4; i++)
            u8(b >> (8 * i));
    }
    void str(const char* s)
    {
        size_t len = s ? strlen(s) : 0;
        if(len > 32)
            len = 32;
        u8(uint32_t(len));
        for(size_t i = 0; i < len; i++)
            u8(uint8_t(s[i]));
    }
    void id3(const char* id)
    {
        for(int i = 0; i < 3; i++)
            u8(id && id[0] ? uint8_t(id[i]) : 0);
    }
};

struct Reader
{
    const uint8_t* p;
    int            n;
    int            i  = 0;
    bool           ok = true;
    uint32_t       u8()
    {
        if(i >= n)
        {
            ok = false;
            return 0;
        }
        return p[i++];
    }
    uint32_t u16()
    {
        const uint32_t a = u8();
        return a | (u8() << 8);
    }
    float f32()
    {
        uint32_t b = 0;
        for(int k = 0; k < 4; k++)
            b |= u8() << (8 * k);
        float v;
        memcpy(&v, &b, 4);
        return v;
    }
    // testo in out (cap compreso lo 0 finale): il resto viene troncato
    void str(char* out, int cap)
    {
        const int len = int(u8());
        int       k   = 0;
        for(int j = 0; j < len; j++)
        {
            const char c = char(u8());
            if(k < cap - 1)
                out[k++] = c;
        }
        out[k] = 0;
    }
    void id3(char out[4])
    {
        for(int k = 0; k < 3; k++)
            out[k] = char(u8());
        out[3] = 0;
    }
};

int Cpu(const ui::Slot* slots)
{
    int c = ui::T::kCpuBase;
    for(int i = 0; i < ui::kSlots; i++)
        c += ui::Info(slots[i].fx).cost;
    return c;
}
}  // namespace

size_t Pack7(const uint8_t* in, size_t n, uint8_t* out)
{
    size_t o = 0;
    for(size_t i = 0; i < n; i += 7)
    {
        const size_t g   = n - i < 7 ? n - i : 7;
        uint8_t      msb = 0;
        for(size_t k = 0; k < g; k++)
            if(in[i + k] & 0x80)
                msb |= uint8_t(1u << k);
        out[o++] = msb;
        for(size_t k = 0; k < g; k++)
            out[o++] = in[i + k] & 0x7F;
    }
    return o;
}

int Unpack7(const uint8_t* in, size_t n, uint8_t* out)
{
    int o = 0;
    for(size_t i = 0; i < n; i += 8)
    {
        const uint8_t msb = in[i];
        const size_t  g   = n - i - 1 < 7 ? n - i - 1 : 7;
        if(g == 0)
            return -1;
        for(size_t k = 0; k < g; k++)
            out[o++] = uint8_t(in[i + 1 + k] | (((msb >> k) & 1u) << 7));
    }
    return o;
}

void Link::Init(ui::Setlist* live, ui::Setlist* staging, ui::Ui* ui, TxFn tx, SaveFn save,
                const char* firmware)
{
    live_    = live;
    staging_ = staging;
    ui_      = ui;
    tx_      = tx;
    save_    = save;
    fw_      = firmware;
}

void Link::Feed(uint8_t b, uint32_t now)
{
    if(b == 0xF0)
    {
        in_sx_ = true;
        rx_n_  = 0;
        rx_[rx_n_++] = b;
        return;
    }
    if(!in_sx_ || b >= 0xF8)  // fuori dai SysEx, o real-time MIDI: ignorato
        return;
    if(b != 0xF7 && (b & 0x80))
    {
        in_sx_ = false;  // status inatteso: messaggio scartato
        return;
    }
    if(rx_n_ >= kMaxSysex)
    {
        in_sx_ = false;
        return;
    }
    rx_[rx_n_++] = b;
    if(b != 0xF7)
        return;
    in_sx_ = false;

    // F0 7D 4F 4D ver cmd seq ... chk F7
    const int n = rx_n_;
    if(n < 9 || memcmp(rx_ + 1, kHeader, 3) != 0)
        return;
    uint8_t chk = 0;
    for(int i = 4; i < n - 2; i++)
        chk ^= rx_[i];
    if((chk & 0x7F) != rx_[n - 2] || rx_[4] != kProtocolVersion)
        return;  // rovinato o di un'altra versione: si ignora, l'app andrà in timeout
    static uint8_t data[kMaxSysex];
    const int      dn = Unpack7(rx_ + 7, size_t(n - 9), data);
    if(dn < 0 && n - 9 > 0)
        return;
    host_    = true;
    last_rx_ = now;
    Handle(rx_[5], rx_[6], data, dn < 0 ? 0 : dn, now);
}

void Link::Send(uint8_t c, uint8_t seq, const uint8_t* d, size_t n)
{
    static uint8_t out[kMaxSysex];
    size_t         o = 0;
    out[o++]         = 0xF0;
    for(uint8_t h : kHeader)
        out[o++] = h;
    const size_t body = o;
    out[o++]          = kProtocolVersion;
    out[o++]          = c & 0x7F;
    out[o++]          = seq & 0x7F;
    o += Pack7(d, n, out + o);
    uint8_t chk = 0;
    for(size_t i = body; i < o; i++)
        chk ^= out[i];
    out[o++] = chk & 0x7F;
    out[o++] = 0xF7;
    if(tx_)
        tx_(out, o);
}

void Link::Ack(uint8_t seq, uint8_t st) { Send(cmd::kAck, seq, &st, 1); }

uint8_t Link::ReadSong(const uint8_t* d, int n, int& idx, ui::Song& s) const
{
    Reader r{d, n};
    idx = int(r.u8());
    s   = ui::Song{};
    r.str(s.title, sizeof(s.title));
    s.bpm         = uint16_t(r.u16());
    const int nsl = int(r.u8());
    if(!r.ok || nsl != ui::kSlots)
        return status::kBadFormat;
    for(int i = 0; i < nsl; i++)
    {
        char id[4];
        r.id3(id);
        const uint32_t flags = r.u8();
        const int      np    = int(r.u8());
        float          v[ui::kMaxParams] = {};
        for(int k = 0; k < np; k++)
        {
            const float x = r.f32();
            if(k < ui::kMaxParams)
                v[k] = x;
        }
        if(!r.ok)
            return status::kBadFormat;
        if(!id[0] && !id[1] && !id[2])
            continue;
        const ui::FxId f = ui::FxById(id);
        if(f == ui::kNoFx)
            return status::kUnknownModule;
        if(np != ui::Info(f).np)
            return status::kBadFormat;
        s.slots[i].fx = f;
        s.slots[i].on = flags & 1;
        memcpy(s.slots[i].p, v, sizeof(v));
    }
    store::Sanitize(s);
    if(Cpu(s.slots) > ui::T::kCpuMax)
        return status::kCpuOver;
    return status::kOk;
}

size_t Link::WriteSong(int idx, const ui::Song& s, const ui::Slot* slots, uint8_t* out) const
{
    Writer w{out};
    w.u8(uint32_t(idx));
    w.str(s.title);
    w.u16(s.bpm);
    w.u8(ui::kSlots);
    for(int i = 0; i < ui::kSlots; i++)
    {
        const ui::Slot& sl = slots[i];
        if(sl.fx == ui::kNoFx)
        {
            w.id3(nullptr);
            w.u8(0);
            w.u8(0);
            continue;
        }
        const ui::FxInfo& m = ui::Info(sl.fx);
        w.id3(m.id);
        w.u8(sl.on ? 1 : 0);
        w.u8(m.np);
        for(int k = 0; k < m.np; k++)
            w.f32(sl.p[k]);
    }
    return w.n;
}

void Link::Handle(uint8_t c, uint8_t seq, const uint8_t* d, int n, uint32_t now)
{
    static uint8_t out[kMaxPayload];
    Reader         r{d, n};
    switch(c)
    {
        case cmd::kHello:
        {
            Writer w{out};
            w.u8(kProtocolVersion);
            w.str(fw_);
            w.u8(ui::kSlots);
            w.u8(ui::kMaxSongs);
            w.u8(ui::T::kCpuBase);
            w.u8(ui::T::kCpuMax);
            w.u8(uint32_t(ui::FxCount()));
            w.u8(uint32_t(live_->count));
            w.u8(uint8_t(int8_t(ui::T::kMasterMinDb)));  // volume generale: limiti in dB (con segno)
            w.u8(uint8_t(int8_t(ui::T::kMasterMaxDb)));
            Send(c | cmd::kReply, seq, out, w.n);
            state_sig_ = ~0ull;  // al prossimo Poll manda anche lo stato
            return;
        }
        case cmd::kGetModule:
        {
            const int i = int(r.u8());
            if(!r.ok || i >= ui::FxCount())
                return Ack(seq, status::kBadIndex);
            const ui::FxInfo& m = ui::Info(ui::FxId(i + 1));
            Writer            w{out};
            w.u8(uint32_t(i));
            w.id3(m.id);
            w.str(m.name);
            w.str(m.abbr);
            w.u8(m.color >> 16);
            w.u8(m.color >> 8);
            w.u8(m.color);
            w.u8(m.cost);
            w.u8(m.np);
            for(int k = 0; k < m.np; k++)
            {
                const ui::Param& q = m.params[k];
                w.str(q.k);
                w.str(q.n);
                w.str(q.u);
                w.f32(q.min);
                w.f32(q.max);
                w.f32(q.step);
                w.f32(q.def);
                w.u8(q.dec);
                w.u8(q.opts ? q.nopts : 0);
                for(int o = 0; q.opts && o < q.nopts; o++)
                    w.str(q.opts[o]);
            }
            if(w.ovf)
                return Ack(seq, status::kBadFormat);
            return Send(c | cmd::kReply, seq, out, w.n);
        }
        case cmd::kGetSetlist:
        {
            Writer w{out};
            w.str(live_->name);
            w.u8(uint32_t(live_->count));
            w.u8(uint32_t(ui_->SongIndex()));
            return Send(c | cmd::kReply, seq, out, w.n);
        }
        case cmd::kGetSong:
        {
            const int i = int(r.u8());
            if(!r.ok || i >= live_->count)
                return Ack(seq, status::kBadIndex);
            const ui::Song& s = live_->songs[i];
            return Send(c | cmd::kReply, seq, out, WriteSong(i, s, s.slots, out));
        }
        case cmd::kGetLive:
        {
            const int i = ui_->SongIndex();
            return Send(c | cmd::kReply, seq, out, WriteSong(i, live_->songs[i], ui_->Work(), out));
        }
        case cmd::kWriteBegin:
        {
            char name[ui::kNameMax + 1];
            r.str(name, sizeof(name));
            const int count = int(r.u8());
            if(!r.ok)
                return Ack(seq, status::kBadFormat);
            if(count < 1 || count > ui::kMaxSongs)
                return Ack(seq, status::kTooMany);
            memset(staging_, 0, sizeof(*staging_));  // niente copia temporanea: lo stack è piccolo
            memcpy(staging_->name, name, sizeof(name));
            staging_->count = count;
            memset(got_, 0, sizeof(got_));
            writing_ = true;
            return Ack(seq, status::kOk);
        }
        case cmd::kWriteSong:
        {
            if(!writing_)
                return Ack(seq, status::kNoWrite);
            int     i;
            ui::Song s;
            const uint8_t st = ReadSong(d, n, i, s);
            if(st != status::kOk)
                return Ack(seq, st);
            if(i >= staging_->count)
                return Ack(seq, status::kBadIndex);
            staging_->songs[i] = s;
            got_[i / 8] |= uint8_t(1u << (i % 8));
            return Ack(seq, status::kOk);
        }
        case cmd::kWriteCommit:
        {
            if(!writing_)
                return Ack(seq, status::kNoWrite);
            for(int i = 0; i < staging_->count; i++)
                if(!(got_[i / 8] & (1u << (i % 8))))
                    return Ack(seq, status::kNoWrite);
            writing_ = false;
            *live_   = *staging_;
            const bool ok = save_ ? save_() : true;
            const int cur = ui_->SongIndex();  // resta sul brano attuale, se c'è ancora
            ui_->Reload(live_->count, cur < live_->count ? cur : 0, now);
            return Ack(seq, ok ? status::kOk : status::kFlash);
        }
        case cmd::kWriteAbort: writing_ = false; return Ack(seq, status::kOk);
        case cmd::kPutSong:
        {
            int      i;
            ui::Song s;
            const uint8_t st = ReadSong(d, n, i, s);
            if(st != status::kOk)
                return Ack(seq, st);
            if(i >= live_->count)
                return Ack(seq, status::kBadIndex);
            live_->songs[i] = s;
            const bool ok = save_ ? save_() : true;
            if(i == ui_->SongIndex())
                ui_->SavedFromApp();
            return Ack(seq, ok ? status::kOk : status::kFlash);
        }
        case cmd::kLiveSong:
        {
            int      i;
            ui::Song s;
            const uint8_t st = ReadSong(d, n, i, s);
            if(st != status::kOk)
                return Ack(seq, st);
            if(i >= live_->count)
                return Ack(seq, status::kBadIndex);
            if(i != ui_->SongIndex())
                ui_->SelectSong(i, now);
            // titolo e BPM cambiano subito (in RAM: in flash al prossimo salvataggio)
            memcpy(live_->songs[i].title, s.title, sizeof(s.title));
            live_->songs[i].bpm = s.bpm;
            ui_->SetWork(s.slots, now);
            return Ack(seq, status::kOk);
        }
        case cmd::kSetParam:
        {
            const int   si = int(r.u8()), sl = int(r.u8()), pi = int(r.u8());
            float       v  = r.f32();
            if(!r.ok)
                return Ack(seq, status::kBadFormat);
            if(si != ui_->SongIndex() || sl >= ui::kSlots)
                return Ack(seq, status::kBadIndex);
            const ui::Slot& s = ui_->Work()[sl];
            if(s.fx == ui::kNoFx || pi >= ui::Info(s.fx).np)
                return Ack(seq, status::kBadIndex);
            const ui::Param& q = ui::Info(s.fx).params[pi];
            if(std::isnan(v))
                return Ack(seq, status::kBadFormat);
            if(q.step > 0)
                v = roundf(v / q.step) * q.step;
            v = v < q.min ? q.min : (v > q.max ? q.max : v);
            ui_->SetParam(sl, pi, v);
            return Ack(seq, status::kOk);
        }
        case cmd::kSelectSong:
        {
            const int i = int(r.u8());
            if(!r.ok || i >= live_->count)
                return Ack(seq, status::kBadIndex);
            ui_->SelectSong(i, now);
            return Ack(seq, status::kOk);
        }
        case cmd::kSetMaster:  // volume generale in dB, i8 (non fa parte dei preset, non va in flash)
        {
            const int db = int(int8_t(uint8_t(r.u8())));
            if(!r.ok)
                return Ack(seq, status::kBadFormat);
            ui_->SetMasterDb(db, now);
            return Ack(seq, status::kOk);
        }
        default: return Ack(seq, status::kUnknownCommand);
    }
}

void Link::Poll(uint32_t now)
{
    if(!host_)
        return;
    const uint32_t flags = (ui_->Bypassed() ? 1u : 0u) | (ui_->Dirty() ? 2u : 0u);
    const uint32_t edits = ui_->EditCount() & 0xFF;
    const uint8_t  vol   = uint8_t(int8_t(ui_->MasterDb()));
    const uint64_t sig   = uint64_t(ui_->SongIndex()) | flags << 8 | uint64_t(ui_->Scene()) << 16 | uint64_t(edits) << 24
                         | uint64_t(vol) << 32;
    if(sig == state_sig_ || now - state_sent_ < 30)  // al massimo ~30 messaggi al secondo
        return;
    state_sig_  = sig;
    state_sent_ = now;
    const uint8_t d[5] = {uint8_t(ui_->SongIndex()), uint8_t(flags), uint8_t(ui_->Scene()), uint8_t(edits), vol};
    Send(cmd::kState, 0, d, sizeof(d));
}
}  // namespace om::link

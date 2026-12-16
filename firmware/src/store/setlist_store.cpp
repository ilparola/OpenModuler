#include "store/setlist_store.h"
#include <cmath>
#include <cstring>

namespace om::store
{
uint32_t Crc32(const void* data, size_t n)
{
    const uint8_t* p   = static_cast<const uint8_t*>(data);
    uint32_t       crc = 0xFFFFFFFFu;
    for(size_t i = 0; i < n; i++)
    {
        crc ^= p[i];
        for(int k = 0; k < 8; k++)
            crc = (crc >> 1) ^ (0xEDB88320u & (0u - (crc & 1u)));
    }
    return ~crc;
}

static uint32_t ImageCrc(const Image& im) { return Crc32(&im, offsetof(Image, crc)); }

void Sanitize(ui::Song& s)
{
    s.title[ui::kTitleMax] = 0;
    if(s.bpm < ui::kMinBpm)
        s.bpm = ui::kMinBpm;
    if(s.bpm > ui::kMaxBpm)
        s.bpm = ui::kMaxBpm;
    for(ui::Slot& sl : s.slots)
    {
        if(sl.fx == ui::kNoFx || sl.fx > ui::FxCount())
        {
            sl = ui::Slot();
            continue;
        }
        const ui::FxInfo& m = ui::Info(sl.fx);
        for(int i = 0; i < ui::kMaxParams; i++)
        {
            if(i >= m.np)
            {
                sl.p[i] = 0.f;
                continue;
            }
            const ui::Param& q = m.params[i];
            float&           v = sl.p[i];
            if(std::isnan(v))
                v = q.def;
            v = v < q.min ? q.min : (v > q.max ? q.max : v);
        }
    }
}

void Pack(const ui::Setlist& in, uint32_t seq, Image& out)
{
    memset(&out, 0, sizeof(out));
    out.magic   = kMagic;
    out.version = kVersion;
    out.count   = uint16_t(in.count);
    out.seq     = seq;
    memcpy(out.name, in.name, sizeof(out.name));
    out.name[ui::kNameMax] = 0;
    for(int i = 0; i < in.count && i < ui::kMaxSongs; i++)
    {
        const ui::Song& s = in.songs[i];
        StoredSong&     d = out.songs[i];
        memcpy(d.title, s.title, sizeof(d.title));
        d.title[ui::kTitleMax] = 0;
        d.bpm                  = s.bpm;
        for(int k = 0; k < ui::kSlots; k++)
        {
            const ui::Slot& sl = s.slots[k];
            if(sl.fx == ui::kNoFx)
                continue;
            const ui::FxInfo& m = ui::Info(sl.fx);
            memcpy(d.slots[k].id, m.id, 3);
            d.slots[k].on = sl.on ? 1 : 0;
            d.slots[k].np = uint8_t(m.np);
            memcpy(d.slots[k].p, sl.p, sizeof(sl.p));
        }
    }
    out.crc = ImageCrc(out);
}

static bool Valid(const Image* im)
{
    return im && im->magic == kMagic && im->version == kVersion && im->count >= 1
           && im->count <= ui::kMaxSongs && im->crc == ImageCrc(*im);
}

bool Unpack(const Image& in, ui::Setlist& out)
{
    if(!Valid(&in))
        return false;
    memset(&out, 0, sizeof(out));  // niente copia temporanea da 25 KB: lo stack è piccolo
    memcpy(out.name, in.name, sizeof(out.name));
    out.name[ui::kNameMax] = 0;
    out.count              = in.count;
    for(int i = 0; i < in.count; i++)
    {
        const StoredSong& s = in.songs[i];
        ui::Song&         d = out.songs[i];
        memcpy(d.title, s.title, sizeof(d.title));
        d.bpm = s.bpm;
        for(int k = 0; k < ui::kSlots; k++)
        {
            const StoredSlot& sl = s.slots[k];
            if(!sl.id[0])
                continue;
            char id[4] = {sl.id[0], sl.id[1], sl.id[2], 0};
            const ui::FxId f = ui::FxById(id);
            if(f == ui::kNoFx)
                continue;  // modulo che questo firmware non ha: slot vuoto
            d.slots[k] = ui::NewSlot(f);  // default per i parametri non salvati
            d.slots[k].on = sl.on != 0;
            for(int p = 0; p < sl.np && p < ui::Info(f).np && p < ui::kMaxParams; p++)
                d.slots[k].p[p] = sl.p[p];
        }
        Sanitize(d);
    }
    return true;
}

const Image* Newest(const Image* a, const Image* b)
{
    const bool va = Valid(a), vb = Valid(b);
    if(va && vb)
        return int32_t(a->seq - b->seq) >= 0 ? a : b;
    return va ? a : (vb ? b : nullptr);
}
}  // namespace om::store

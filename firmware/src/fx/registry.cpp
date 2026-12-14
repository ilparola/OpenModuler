#include "registry.h"
#include <cstring>

// dichiarazioni: ogni modulo definisce `const om::fx::ModuleInfo kInfo_<Nome>` nel suo file
#define OM_MODULE(Name) extern const om::fx::ModuleInfo kInfo_##Name;
namespace om::fx::modules
{
#include "modules/modules.def"
}
#undef OM_MODULE

namespace om::fx
{
namespace
{
const ModuleInfo kEmpty = {"", "", "", 0, 0, nullptr, 0, nullptr};

#define OM_MODULE(Name) &modules::kInfo_##Name,
const ModuleInfo* const kModules[] = {
    &kEmpty,
#include "modules/modules.def"
};
#undef OM_MODULE
constexpr int kCount = int(sizeof(kModules) / sizeof(kModules[0])) - 1;
}  // namespace

int ModuleCount() { return kCount; }

const ModuleInfo& GetModule(int index)
{
    return *kModules[index >= 0 && index <= kCount ? index : 0];
}

int FindModule(const char* id)
{
    for(int i = 1; i <= kCount; i++)
        if(strcmp(kModules[i]->id, id) == 0)
            return i;
    return 0;
}
}  // namespace om::fx

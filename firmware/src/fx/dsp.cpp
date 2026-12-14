#include <cmath>
#include "module.h"

namespace om::fx
{
float OnePoleCoeff(float fc, float sample_rate)
{
    return 1.f - expf(-6.2831853f * fc / sample_rate);
}

// sin(2π t) con un polinomio: errore < 0,001, molto più veloce di sinf
float Lfo::SinTurn(float t)
{
    // riporta a -0,5..0,5 e usa la simmetria
    float x = t - 0.5f;
    x       = x - floorf(x + 0.5f);  // -0,5..0,5
    // sin(2π t) = -sin(2π x)
    const float y = 6.2831853f * x;
    const float a = y < 0.f ? -y : y;
    // parabola di Bhaskara/Taylor raffinata
    float s = 1.27323954f * y - 0.405284735f * y * a;
    s       = 0.225f * (s * (s < 0.f ? -s : s) - s) + s;
    return -s;
}
}  // namespace om::fx

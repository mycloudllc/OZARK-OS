/*
 * ozark_limiter: mono look-ahead peak limiter as a LADSPA plugin.
 *
 * Keeps the call mic from clipping on a shout or a bump: the signal is
 * delayed by the look-ahead (5 ms), and the gain needed for the loudest
 * sample in that window is reached by the time it comes out, so peaks are
 * turned down smoothly instead of cut off. The gain comes back up over the
 * release time. A hard clamp at the ceiling stays as a last resort.
 * PipeWire runs it in a filter-chain after echo cancelling and RNNoise.
 *
 * SPDX-License-Identifier: MIT
 */

#include <ladspa.h>
#include <math.h>
#include <stdlib.h>
#include <string.h>

#define LOOKAHEAD_MS 5.0f
#define MAX_LOOKAHEAD 1024 /* samples: 5 ms up to ~200 kHz */

enum {
    PORT_IN,
    PORT_OUT,
    PORT_CEILING,  /* dB */
    PORT_RELEASE,  /* ms */
    PORT_COUNT
};

typedef struct {
    LADSPA_Data *ports[PORT_COUNT];
    unsigned long rate;
    unsigned int la;            /* look-ahead, samples */
    float delay[MAX_LOOKAHEAD]; /* the delayed signal */
    unsigned int pos;
    /* Sliding minimum of the gain each sample needs (monotonic deque) */
    float need[MAX_LOOKAHEAD];
    unsigned int at[MAX_LOOKAHEAD];
    unsigned int head, count;
    unsigned int n;             /* samples seen, for the deque's indices */
    float gain;
} Limiter;

static LADSPA_Handle instantiate(const LADSPA_Descriptor *d, unsigned long rate)
{
    (void)d;
    Limiter *l = calloc(1, sizeof(Limiter));
    if (!l)
        return NULL;
    l->rate = rate;
    unsigned int la = (unsigned int)(rate * LOOKAHEAD_MS / 1000.0f);
    if (la < 1)
        la = 1;
    if (la > MAX_LOOKAHEAD - 1)
        la = MAX_LOOKAHEAD - 1;
    l->la = la;
    return l;
}

static void connect_port(LADSPA_Handle h, unsigned long port, LADSPA_Data *data)
{
    ((Limiter *)h)->ports[port] = data;
}

static void activate(LADSPA_Handle h)
{
    Limiter *l = h;
    memset(l->delay, 0, sizeof(l->delay));
    l->pos = l->head = l->count = l->n = 0;
    l->gain = 1.0f;
}

static void run(LADSPA_Handle h, unsigned long samples)
{
    Limiter *l = h;
    const LADSPA_Data *in = l->ports[PORT_IN];
    LADSPA_Data *out = l->ports[PORT_OUT];
    float ceiling_db = l->ports[PORT_CEILING] ? *l->ports[PORT_CEILING] : -1.0f;
    float release_ms = l->ports[PORT_RELEASE] ? *l->ports[PORT_RELEASE] : 100.0f;
    if (ceiling_db > 0.0f)
        ceiling_db = 0.0f;
    if (release_ms < 1.0f)
        release_ms = 1.0f;
    const float ceiling = powf(10.0f, ceiling_db / 20.0f);
    /* Attack: reach the needed gain within the look-ahead; release: slow */
    const float attack = 1.0f - expf(-1.0f / (l->la * 0.25f));
    const float release = 1.0f - expf(-1000.0f / (release_ms * l->rate));
    const unsigned int la = l->la;

    for (unsigned long i = 0; i < samples; i++) {
        const float x = in[i];
        const float a = fabsf(x);
        const float need = a > ceiling ? ceiling / a : 1.0f;

        /* Push need into the sliding-minimum deque (window = la + 1) */
        while (l->count && l->need[(l->head + l->count - 1) % MAX_LOOKAHEAD] >= need)
            l->count--;
        unsigned int slot = (l->head + l->count) % MAX_LOOKAHEAD;
        l->need[slot] = need;
        l->at[slot] = l->n;
        l->count++;
        while (l->count && l->n - l->at[l->head] > la) {
            l->head = (l->head + 1) % MAX_LOOKAHEAD;
            l->count--;
        }
        const float target = l->need[l->head];
        l->n++;

        /* Follow it: down fast, up slowly */
        if (target < l->gain)
            l->gain += (target - l->gain) * attack;
        else
            l->gain += (target - l->gain) * release;

        /* The delayed sample */
        const float y = l->delay[l->pos];
        l->delay[l->pos] = x;
        l->pos = (l->pos + 1) % la;

        float o = y * l->gain;
        if (o > ceiling)
            o = ceiling;
        else if (o < -ceiling)
            o = -ceiling;
        out[i] = o;
    }
    if (fabsf(l->gain - 1.0f) < 1e-7f)
        l->gain = 1.0f;
}

static void cleanup(LADSPA_Handle h)
{
    free(h);
}

static LADSPA_Descriptor descriptor;
static LADSPA_PortDescriptor port_descriptors[PORT_COUNT];
static const char *port_names[PORT_COUNT];
static LADSPA_PortRangeHint port_hints[PORT_COUNT];

__attribute__((constructor)) static void init(void)
{
    port_descriptors[PORT_IN] = LADSPA_PORT_INPUT | LADSPA_PORT_AUDIO;
    port_descriptors[PORT_OUT] = LADSPA_PORT_OUTPUT | LADSPA_PORT_AUDIO;
    port_descriptors[PORT_CEILING] = port_descriptors[PORT_RELEASE] = LADSPA_PORT_INPUT | LADSPA_PORT_CONTROL;
    port_names[PORT_IN] = "Input";
    port_names[PORT_OUT] = "Output";
    port_names[PORT_CEILING] = "Ceiling (dB)";
    port_names[PORT_RELEASE] = "Release (ms)";
    port_hints[PORT_CEILING].HintDescriptor = LADSPA_HINT_BOUNDED_BELOW | LADSPA_HINT_BOUNDED_ABOVE | LADSPA_HINT_DEFAULT_HIGH;
    port_hints[PORT_CEILING].LowerBound = -24.0f;
    port_hints[PORT_CEILING].UpperBound = 0.0f;
    port_hints[PORT_RELEASE].HintDescriptor = LADSPA_HINT_BOUNDED_BELOW | LADSPA_HINT_BOUNDED_ABOVE | LADSPA_HINT_DEFAULT_LOW;
    port_hints[PORT_RELEASE].LowerBound = 10.0f;
    port_hints[PORT_RELEASE].UpperBound = 1000.0f;

    /* Any value outside the reserved 1-1000 range; not registered */
    descriptor.UniqueID = 4811;
    descriptor.Label = "ozark_limiter";
    descriptor.Properties = LADSPA_PROPERTY_HARD_RT_CAPABLE;
    descriptor.Name = "Ozark look-ahead limiter (mono)";
    descriptor.Maker = "Ozark Mountain Technologies";
    descriptor.Copyright = "MIT";
    descriptor.PortCount = PORT_COUNT;
    descriptor.PortDescriptors = port_descriptors;
    descriptor.PortNames = port_names;
    descriptor.PortRangeHints = port_hints;
    descriptor.instantiate = instantiate;
    descriptor.connect_port = connect_port;
    descriptor.activate = activate;
    descriptor.run = run;
    descriptor.cleanup = cleanup;
}

const LADSPA_Descriptor *ladspa_descriptor(unsigned long index)
{
    return index == 0 ? &descriptor : NULL;
}

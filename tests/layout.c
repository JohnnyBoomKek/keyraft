// Verify the receiver's Linux key positions with the system keyboard maps.
#include <assert.h>
#include <stdio.h>
#include <string.h>
#include <xkbcommon/xkbcommon.h>
#include <xkbcommon/xkbcommon-compose.h>

static xkb_keysym_t key(struct xkb_state *state, int code) {
    return xkb_state_key_get_one_sym(state, code + 8);
}

int main(void) {
    struct xkb_context *ctx = xkb_context_new(XKB_CONTEXT_NO_FLAGS);
    const struct xkb_rule_names names = {
        .model = "pc105", .layout = "us,de,jp", .variant = "intl,,"
    };
    struct xkb_keymap *map = xkb_keymap_new_from_names(ctx, &names, XKB_KEYMAP_COMPILE_NO_FLAGS);
    assert(map);
    struct xkb_state *state = xkb_state_new(map);
    struct xkb_compose_table *table = xkb_compose_table_new_from_locale(
        ctx, "en_US.UTF-8", XKB_COMPOSE_COMPILE_NO_FLAGS);
    assert(table);
    struct xkb_compose_state *compose = xkb_compose_state_new(table, XKB_COMPOSE_STATE_NO_FLAGS);
    assert(key(state, 40) == XKB_KEY_dead_acute);
    assert(key(state, 21) == XKB_KEY_y);
    xkb_compose_state_feed(compose, key(state, 40));
    assert(xkb_compose_state_get_status(compose) == XKB_COMPOSE_COMPOSING);
    xkb_compose_state_feed(compose, key(state, 18));
    assert(xkb_compose_state_get_status(compose) == XKB_COMPOSE_COMPOSED);
    char result[16];
    xkb_compose_state_get_utf8(compose, result, sizeof result);
    assert(strcmp(result,"é") == 0);
    xkb_state_update_mask(state,0,0,0,0,0,1);
    assert(key(state,21) == XKB_KEY_z);
    assert(key(state,86) == XKB_KEY_less);
    assert(key(state,40) == XKB_KEY_adiaeresis);
    xkb_state_update_mask(state,0,0,0,0,0,2);
    assert(key(state,93) == XKB_KEY_Hiragana_Katakana);
    assert(key(state,94) == XKB_KEY_Muhenkan);
    assert(key(state,89) == XKB_KEY_backslash);
    xkb_state_update_key(state,42+8,XKB_KEY_DOWN);
    assert(key(state,89) == XKB_KEY_underscore);
    assert(key(state,124) == XKB_KEY_bar);
    xkb_state_update_key(state,42+8,XKB_KEY_UP);
    xkb_state_update_mask(state,0,0,0,0,0,0);
    assert(key(state,21) == XKB_KEY_y);
    xkb_compose_state_unref(compose);
    xkb_compose_table_unref(table);
    xkb_state_unref(state);
    xkb_keymap_unref(map);
    xkb_context_unref(ctx);
    puts("US International, German ISO, Japanese and dead-key composition passed");
}

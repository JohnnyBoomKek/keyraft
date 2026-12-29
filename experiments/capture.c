// Read only events delivered by the desktop's InputCapture portal. A negative
// callback result immediately ends the single foreground trial.
#include <libei.h>
#include <stdbool.h>
#include <stdint.h>

struct ei *capture_open(int fd) {
    struct ei *client = ei_new_receiver(NULL);
    if (!client) return NULL;
    ei_configure_name(client, "KeyRaft input sharing trial");
    if (ei_setup_backend_fd(client, fd) != 0) {
        ei_unref(client);
        return NULL;
    }
    return client;
}

int capture_dispatch(struct ei *client, int (*emit)(int, int, int)) {
    ei_dispatch(client);
    struct ei_event *event;
    while ((event = ei_get_event(client))) {
        int result = 0;
        switch (ei_event_get_type(event)) {
        case EI_EVENT_SEAT_ADDED:
            ei_seat_bind_capabilities(ei_event_get_seat(event), EI_DEVICE_CAP_POINTER,
                                      EI_DEVICE_CAP_BUTTON, EI_DEVICE_CAP_KEYBOARD,
                                      EI_DEVICE_CAP_SCROLL, NULL);
            break;
        case EI_EVENT_KEYBOARD_KEY:
            result = emit(1, ei_event_keyboard_get_key(event),
                          ei_event_keyboard_get_key_is_press(event));
            break;
        case EI_EVENT_BUTTON_BUTTON:
            result = emit(1, ei_event_button_get_button(event),
                          ei_event_button_get_is_press(event));
            break;
        case EI_EVENT_POINTER_MOTION:
            result = emit(3, (int)ei_event_pointer_get_dx(event),
                          (int)ei_event_pointer_get_dy(event));
            break;
        case EI_EVENT_SCROLL_DISCRETE:
            result = emit(2, 8, -ei_event_scroll_get_discrete_dy(event) / 120);
            if (!result) result = emit(2, 6, ei_event_scroll_get_discrete_dx(event) / 120);
            break;
        case EI_EVENT_DEVICE_STOP_EMULATING:
        case EI_EVENT_DISCONNECT:
        case EI_EVENT_SEAT_REMOVED:
            result = -1;
            break;
        default: break;
        }
        ei_event_unref(event);
        if (result < 0) return -1;
    }
    return 0;
}

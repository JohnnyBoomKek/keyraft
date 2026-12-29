// In-process compositor fixture. Never opens a desktop input device.
#include <libeis.h>
#include <libei.h>
#include <assert.h>
#include <poll.h>

struct ei *capture_open(int);
int capture_dispatch(struct ei *, int (*)(int, int, int));

int trial(int (*emit)(int, int, int)) {
    struct eis *server = eis_new(NULL);
    assert(eis_setup_backend_fd(server) == 0);
    struct ei *client = capture_open(eis_backend_fd_add_client(server));
    assert(client);
    struct pollfd fds[2] = {{eis_get_fd(server), POLLIN, 0}, {ei_get_fd(client), POLLIN, 0}};
    int released = 0;
    for (int i = 0; i < 50 && !released; i++) {
        if (poll(fds, 2, 200) <= 0) break;
        if (fds[0].revents & POLLIN) {
            eis_dispatch(server);
            struct eis_event *event;
            while ((event = eis_get_event(server))) {
                struct eis_client *peer = eis_event_get_client(event);
                if (eis_event_get_type(event) == EIS_EVENT_CLIENT_CONNECT) {
                    eis_client_connect(peer);
                    struct eis_seat *seat = eis_client_new_seat(peer, "Fixture");
                    eis_seat_configure_capability(seat, EIS_DEVICE_CAP_KEYBOARD);
                    eis_seat_configure_capability(seat, EIS_DEVICE_CAP_POINTER);
                    eis_seat_configure_capability(seat, EIS_DEVICE_CAP_BUTTON);
                    eis_seat_configure_capability(seat, EIS_DEVICE_CAP_SCROLL);
                    eis_seat_add(seat);
                    eis_seat_unref(seat);
                } else if (eis_event_get_type(event) == EIS_EVENT_SEAT_BIND) {
                    struct eis_device *dev = eis_seat_new_device(eis_event_get_seat(event));
                    eis_device_configure_name(dev, "KeyRaft trial");
                    eis_device_configure_type(dev, EIS_DEVICE_TYPE_VIRTUAL);
                    eis_device_configure_capability(dev, EIS_DEVICE_CAP_KEYBOARD);
                    eis_device_configure_capability(dev, EIS_DEVICE_CAP_POINTER);
                    eis_device_configure_capability(dev, EIS_DEVICE_CAP_BUTTON);
                    eis_device_add(dev);
                    eis_device_resume(dev);
                    eis_device_start_emulating(dev, 1);
                    eis_device_pointer_motion(dev, 3, -4);
                    eis_device_button_button(dev, 272, true);
                    eis_device_button_button(dev, 272, false);
                    eis_device_keyboard_key(dev, 29, true);
                    eis_device_keyboard_key(dev, 42, true);
                    eis_device_keyboard_key(dev, 1, true);
                    eis_device_frame(dev, eis_now(server));
                    eis_device_unref(dev);
                }
                eis_event_unref(event);
            }
        }
        if (fds[1].revents & POLLIN) released = capture_dispatch(client, emit) < 0;
    }
    ei_unref(client);
    eis_unref(server);
    return released;
}

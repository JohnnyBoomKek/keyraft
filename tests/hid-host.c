// A diagnostic host. Resolve the paired Mac's service once, cache its
// advertised ports and descriptor, then ask for the protocol on each link.
#include <bluetooth/bluetooth.h>
#include <bluetooth/l2cap.h>
#include <bluetooth/sdp.h>
#include <bluetooth/sdp_lib.h>
#include <poll.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

static void fail(const char *what) {
  perror(what);
  exit(1);
}

static int port(sdp_record_t *record, int extra) {
  sdp_list_t *list = NULL;
  int result = extra ? sdp_get_add_access_protos(record, &list)
                     : sdp_get_access_protos(record, &list);
  if (result < 0)
    return -1;
  int psm = sdp_get_proto_port(list, L2CAP_UUID);
  for (sdp_list_t *p = list; p; p = p->next)
    sdp_list_free(p->data, NULL);
  sdp_list_free(list, NULL);
  return psm;
}

static sdp_record_t *discover(const bdaddr_t *peer, sdp_session_t **link) {
  sdp_session_t *session = sdp_connect(BDADDR_ANY, peer, SDP_RETRY_IF_BUSY);
  if (!session)
    fail("SDP connection");
  uuid_t uuid;
  uint32_t range = 0x0000ffff;
  sdp_uuid16_create(&uuid, HID_SVCLASS_ID);
  sdp_list_t *search = sdp_list_append(NULL, &uuid);
  sdp_list_t *attrs = sdp_list_append(NULL, &range);
  sdp_list_t *records = NULL;
  if (sdp_service_search_attr_req(session, search, SDP_ATTR_REQ_RANGE, attrs,
                                  &records) < 0)
    fail("SDP query");
  *link = session;
  sdp_list_free(search, NULL);
  sdp_list_free(attrs, NULL);
  if (!records || records->next) {
    fprintf(stderr, "Expected one keyboard service, got %u\n",
            sdp_list_len(records));
    exit(1);
  }
  sdp_record_t *record = records->data;
  sdp_list_free(records, NULL);
  return record;
}

static int channel(const bdaddr_t *peer, int psm) {
  int fd = socket(AF_BLUETOOTH, SOCK_SEQPACKET, BTPROTO_L2CAP);
  if (fd < 0)
    fail("L2CAP socket");
  struct bt_security security = {.level = BT_SECURITY_HIGH};
  if (setsockopt(fd, SOL_BLUETOOTH, BT_SECURITY, &security, sizeof security))
    fail("Bluetooth security");
  struct sockaddr_l2 remote = {
      .l2_family = AF_BLUETOOTH, .l2_bdaddr = *peer, .l2_psm = htobs(psm)};
  if (connect(fd, (struct sockaddr *)&remote, sizeof remote))
    fail("L2CAP connect");
  socklen_t len = sizeof security;
  if (getsockopt(fd, SOL_BLUETOOTH, BT_SECURITY, &security, &len) ||
      security.level < BT_SECURITY_HIGH)
    fail("Insecure link");
  printf("Opened encrypted PSM %d\n", psm);
  return fd;
}

int main(void) {
  setbuf(stdout, NULL);
  bdaddr_t peer;
  const char *address = getenv("KEYRAFT_MAC");
  if (!address || str2ba(address, &peer) < 0)
    return 2;
  alarm(21);
  sdp_session_t *link;
  sdp_record_t *record = discover(&peer, &link);
  int control = port(record, 0), input = port(record, 1);
  printf("Discovered control %d, input %d\n", control, input);
  sdp_data_t *d = sdp_data_get(record, SDP_ATTR_HID_DESCRIPTOR_LIST);
  while (d && SDP_IS_SEQ(d->dtd))
    d = d->val.dataseq;
  if (!d || d->dtd != SDP_UINT8 || d->val.uint8 != 0x22 || !d->next ||
      !SDP_IS_TEXT_STR(d->next->dtd)) {
    fprintf(stderr, "No report descriptor\n");
    return 1;
  }
  printf("Report descriptor size %d\n", d->next->unitSize - 1);
  if (control != 17 || input != 19)
    return 1;
  int failures = 0;
  for (int i = 0; i < 2; ++i) {
    if (i) {
      sleep(4);
      puts("Reconnecting using cached record");
    }
    int a = channel(&peer, port(record, 0));
    int b = channel(&peer, port(record, 1));
    if (!i)
      sdp_close(link);
    usleep(500000);
    unsigned char request = 0x60, response[16];
    int sent = send(a, &request, 1, MSG_NOSIGNAL) == 1;
    struct pollfd wait = {.fd = a, .events = POLLIN};
    ssize_t n = sent && poll(&wait, 1, 2000) > 0
                    ? recv(a, response, sizeof response, 0)
                    : -1;
    if (n != 2 || response[0] != 0xa0 || response[1] != 1) {
      fprintf(stderr, "Missing or invalid GET_PROTOCOL response\n");
      failures++;
    } else {
      puts("Report protocol confirmed");
    }
    close(b);
    close(a);
  }
  sdp_record_free(record);
  return failures ? 1 : 0;
}

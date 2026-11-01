#ifndef BLK_QOS_ABI_H
#define BLK_QOS_ABI_H
#include <linux/blkdev.h>
#define queue_rq_qos_mutex(q) (*(q)->rq_qos_mutex_ptr)
#endif

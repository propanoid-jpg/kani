// Copyright Kani Contributors
// SPDX-License-Identifier: Apache-2.0 OR MIT

#include <io.h>
#include <sys/stat.h>
#define R_OK 4
#define W_OK 2
#define S_ISDIR(mode) (((mode) & _S_IFMT) == _S_IFDIR)
#define S_ISFIFO(mode) (((mode) & _S_IFMT) == _S_IFIFO)
void alarm(unsigned seconds);

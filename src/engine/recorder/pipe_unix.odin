#+build darwin, linux
package recorder

import "core:sys/posix"

@(private)
pipe_keep_running_when_closed :: proc() {
  posix.signal(.SIGPIPE, auto_cast posix.SIG_IGN)
}

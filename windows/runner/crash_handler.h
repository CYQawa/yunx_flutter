#ifndef RUNNER_CRASH_HANDLER_H_
#define RUNNER_CRASH_HANDLER_H_

// Installs a process-wide unhandled exception handler that writes a crash
// report and shows a native Win32 dialog before the process exits.
void InstallCrashHandler();

#endif  // RUNNER_CRASH_HANDLER_H_

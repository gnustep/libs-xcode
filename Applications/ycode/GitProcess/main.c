/*
   Project: Ycode

   Copyright (C) 2025 Free Software Foundation

   Author: Gregory Casamento

   Created: 2025-01-15

   This application is free software; you can redistribute it and/or
   modify it under the terms of the GNU General Public
   License as published by the Free Software Foundation; either
   version 3 of the License, or (at your option) any later version.

   This application is distributed in the hope that it will be useful,
   but WITHOUT ANY WARRANTY; without even the implied warranty of
   MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the GNU
   General Public License for more details.

   You should have received a copy of the GNU General Public
   License along with this application; if not, see
   <https://www.gnu.org/licenses/>.
*/

/* Run Git or GitHub CLI in an isolated process group (POSIX) or kill-on-close job (Windows).
   The IDE owns cancellation and deadlines. Arguments never pass through a shell. */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#ifdef _WIN32
#include <windows.h>

/* Quote one argument according to the Windows C runtime's argv rules. */
static char *
quote_argument (char *out, const char *arg)
{
  unsigned int slashes = 0;
  *out++ = '"';
  for (;; arg++)
    {
      if (*arg == '\\')
        {
          slashes++;
          continue;
        }
      if (*arg == '"' || !*arg)
        {
          unsigned int count = slashes * 2 + (*arg == '"' ? 1 : 0);
          while (count--)
            *out++ = '\\';
        }
      else
        while (slashes--)
          *out++ = '\\';
      slashes = 0;
      if (!*arg)
        break;
      *out++ = *arg;
    }
  *out++ = '"';
  return out;
}
#else
#include <unistd.h>
#endif

int
main (int argc, char **argv)
{
  const char *tool = "git";
  if (argc > 1 && strcmp (argv[1], "--github") == 0)
    {
      tool = "gh";
      argc--;
      argv++;
    }
#ifdef _WIN32
  HANDLE job = CreateJobObject (NULL, NULL);
  JOBOBJECT_EXTENDED_LIMIT_INFORMATION limits;
  STARTUPINFOA startup;
  PROCESS_INFORMATION process;
  DWORD status;
  size_t length = 16;
  int i;
  char *command, *out;
  if (!job)
    return 127;
  memset (&limits, 0, sizeof (limits));
  limits.BasicLimitInformation.LimitFlags = JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE;
  if (!SetInformationJobObject (job, JobObjectExtendedLimitInformation,
                                &limits, sizeof (limits)))
    {
      CloseHandle (job);
      return 127;
    }
  for (i = 1; i < argc; i++)
    length += strlen (argv[i]) * 2 + 4;
  command = malloc (length);
  if (!command)
    {
      CloseHandle (job);
      return 127;
    }
  out = quote_argument (command, tool);
  for (i = 1; i < argc; i++)
    {
      *out++ = ' ';
      out = quote_argument (out, argv[i]);
    }
  *out = 0;
  memset (&startup, 0, sizeof (startup));
  startup.cb = sizeof (startup);
  startup.dwFlags = STARTF_USESTDHANDLES;
  startup.hStdInput = GetStdHandle (STD_INPUT_HANDLE);
  startup.hStdOutput = GetStdHandle (STD_OUTPUT_HANDLE);
  startup.hStdError = GetStdHandle (STD_ERROR_HANDLE);
  if (!CreateProcessA (NULL, command, NULL, NULL, TRUE,
                       CREATE_SUSPENDED | CREATE_NO_WINDOW, NULL, NULL,
                       &startup, &process))
    {
      fprintf (stderr, "Ycode: cannot launch %s (%lu)\n", tool,
               GetLastError ());
      free (command);
      CloseHandle (job);
      return 127;
    }
  free (command);
  if (!AssignProcessToJobObject (job, process.hProcess))
    {
      TerminateProcess (process.hProcess, 127);
      CloseHandle (process.hThread);
      CloseHandle (process.hProcess);
      CloseHandle (job);
      return 127;
    }
  ResumeThread (process.hThread);
  CloseHandle (process.hThread);
  WaitForSingleObject (process.hProcess, INFINITE);
  GetExitCodeProcess (process.hProcess, &status);
  CloseHandle (process.hProcess);
  CloseHandle (job);
  return (int)status;
#else
  (void)argc;
  /* NSTask may already have made this child a group leader. */
  if (setpgid (0, 0) != 0 && getpgrp () != getpid ())
    {
      perror ("Ycode: cannot isolate Git process group");
      return 127;
    }
  argv[0] = (char *)tool;
  execvp (tool, argv);
  fprintf (stderr, "Ycode: cannot launch %s: ", tool);
  perror (NULL);
  return 127;
#endif
}

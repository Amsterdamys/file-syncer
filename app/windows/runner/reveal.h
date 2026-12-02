#ifndef RUNNER_REVEAL_H_
#define RUNNER_REVEAL_H_

#include <string>
#include <vector>

// Shows the files |names| of |folder| selected in Explorer and returns at
// once: the work is done on a thread of its own, because Explorer can take
// its time.
//
// A window that already shows the folder is used, and the files are
// selected in it. With none open, Windows itself is asked for one
// (SHOpenFolderAndSelectItems), not the program explorer.exe: started as a
// program, Explorer opens one more window every time and can select one
// file only.
//
// The window is then put on top of the others. The keyboard is asked for
// and Windows decides: while somebody types in another program it stays
// there, so that what is typed does not land on the selected files.
void RevealInExplorer(std::wstring folder, std::vector<std::wstring> names);

#endif  // RUNNER_REVEAL_H_

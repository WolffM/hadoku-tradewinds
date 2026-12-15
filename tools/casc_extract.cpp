// Extracts files by file data id from a local CASC storage. Usage: ex <storage*product> <outdir> < ids
#include "CascLib.h"
#include <cstdio>
#include <vector>
#include <string>
#include <iostream>
int main(int argc, char** argv) {
  HANDLE st;
  if (!CascOpenStorage(argv[1], 0, &st)) { fprintf(stderr, "open storage failed %u\n", GetCascError()); return 1; }
  unsigned id; int ok = 0, bad = 0;
  while (std::cin >> id) {
    HANDLE f;
    if (!CascOpenFile(st, CASC_FILE_DATA_ID(id), 0, CASC_OPEN_BY_FILEID, &f)) { bad++; continue; }
    std::vector<char> buf; char tmp[1 << 16]; DWORD got = 0;
    while (CascReadFile(f, tmp, sizeof tmp, &got) && got) buf.insert(buf.end(), tmp, tmp + got);
    CascCloseFile(f);
    std::string p = std::string(argv[2]) + "/" + std::to_string(id);
    FILE* o = fopen(p.c_str(), "wb"); fwrite(buf.data(), 1, buf.size(), o); fclose(o); ok++;
  }
  fprintf(stderr, "ok %d missing %d\n", ok, bad);
  CascCloseStorage(st);
}

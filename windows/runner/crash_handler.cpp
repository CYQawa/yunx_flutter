#include "crash_handler.h"

#include <windows.h>

#include <cstdint>
#include <cstdio>
#include <filesystem>
#include <fstream>
#include <sstream>
#include <string>
#include <vector>

namespace {

std::wstring ReportDirectory() {
  wchar_t local_app_data[MAX_PATH] = {};
  const DWORD length = ::GetEnvironmentVariableW(
      L"LOCALAPPDATA", local_app_data, MAX_PATH);
  std::wstring base = length > 0 ? std::wstring(local_app_data, length)
                                 : std::wstring(L".");
  const std::wstring dir = base + L"\\YunX\\crash";
  ::CreateDirectoryW((base + L"\\YunX").c_str(), nullptr);
  ::CreateDirectoryW(dir.c_str(), nullptr);
  return dir;
}

std::string Utf8(const std::wstring& value) {
  if (value.empty()) return {};
  const int size = ::WideCharToMultiByte(CP_UTF8, 0, value.c_str(), -1, nullptr,
                                         0, nullptr, nullptr);
  if (size <= 1) return {};
  std::string out(static_cast<size_t>(size), '\0');
  ::WideCharToMultiByte(CP_UTF8, 0, value.c_str(), -1, out.data(), size,
                        nullptr, nullptr);
  out.resize(static_cast<size_t>(size - 1));
  return out;
}

LONG WINAPI Handler(EXCEPTION_POINTERS* info) {
  SYSTEMTIME now = {};
  ::GetLocalTime(&now);

  const DWORD code = info != nullptr && info->ExceptionRecord != nullptr
                         ? info->ExceptionRecord->ExceptionCode
                         : 0;
  const void* address = info != nullptr && info->ExceptionRecord != nullptr
                            ? info->ExceptionRecord->ExceptionAddress
                            : nullptr;

  std::vector<void*> frames(32);
  const USHORT frame_count = ::CaptureStackBackTrace(
      0, static_cast<DWORD>(frames.size()), frames.data(), nullptr);

  std::wostringstream report;
  report << L"=== 云析崩溃报告 ===\r\n";
  report << L"时间: " << now.wYear << L"-" << now.wMonth << L"-" << now.wDay
         << L" " << now.wHour << L":" << now.wMinute << L":" << now.wSecond
         << L"\r\n";
  report << L"异常码: 0x" << std::hex << code << std::dec << L"\r\n";
  report << L"异常地址: 0x" << std::hex
         << reinterpret_cast<uintptr_t>(address) << std::dec << L"\r\n";
  report << L"线程: " << ::GetCurrentThreadId() << L"\r\n\r\n";
  report << L"=== 调用栈 ===\r\n";
  for (USHORT i = 0; i < frame_count; ++i) {
    report << L"  #" << i << L" 0x" << std::hex
           << reinterpret_cast<uintptr_t>(frames[i]) << std::dec << L"\r\n";
  }

  const std::wstring dir = ReportDirectory();
  wchar_t file_name[64] = {};
  ::swprintf_s(file_name, L"\\crash_%04d%02d%02d_%02d%02d%02d.txt",
               now.wYear, now.wMonth, now.wDay, now.wHour, now.wMinute,
               now.wSecond);
  const std::wstring path = dir + file_name;

  const std::string utf8 = Utf8(report.str());
  std::ofstream out(std::filesystem::path(path), std::ios::binary | std::ios::trunc);
  out.write(utf8.data(), static_cast<std::streamsize>(utf8.size()));
  out.close();

  std::wstring dialog = L"云析遇到了无法恢复的错误。\r\n\r\n";
  dialog += report.str();
  dialog += L"\r\n崩溃报告已保存到:\r\n" + path;

  ::MessageBoxW(nullptr, dialog.c_str(), L"云析发生崩溃",
                MB_OK | MB_ICONERROR | MB_TOPMOST);
  return EXCEPTION_EXECUTE_HANDLER;
}

}  // namespace

void InstallCrashHandler() {
  ::SetUnhandledExceptionFilter(Handler);
}

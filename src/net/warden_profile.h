// Recorded responses of an unmodified 3.3.5a (12340) client. Generated; do not edit.
#pragma once
#include <cstdint>
namespace wb::warden_profile {
struct Memory { uint32_t address; const char* hex; };
inline constexpr Memory kMemory[] = {
  {4623652, "578B7D08578BF1"},
  {10010636, "8166443FFF1FFFD9565CD95E"},
  {5417948, "7734FF2485"},
  {8491566, "8B4D10890D"},
  {5345746, "746583F9177760"},
  {7246064, "8950108B450C"},
  {7860712, "742DF6407C"},
  {10714892, "BB8D243FD4D0313E"},
  {9990741, "8B878000000089463C"},
  {10000022, "894644894E54"},
  {7517484, "7518683B010000"},
  {5081862, "6840AAB600C60200"},
  {7452688, "8B81CC07000025000000"},
  {5283280, "558BECB8084E0000E8731DF0"},
  {5265823, "72118B5518"},
  {11154396, "D893FEC0488C11C1"},
  {5284488, "7507C7451400000000"},
  {5296496, "558BEC81ECE80D00006A0AE8"},
  {7739760, "01BE80000000E805B6FFFF"},
  {5124558, "8BF08D4608"},
  {5090917, "E886EE1D0083C40C"},
  {10694516, "2F549A416F12033B"},
  {4609669, "8986100F00"},
  {5296823, "75166824020000"},
  {4198410, "CCCCCCCCCCCC"},
  {4609675, "5E5DC20800"},
  {11287980, "04000000903C9F00"},
  {4618113, "FF1554F79D003B470C89"},
  {5345728, "558B"},
  {7726137, "7414"},
  {8016620, "7417"},
  {8016079, "0F8462010000"},
  {8054762, "7506"},
  {9995315, "75440FB75E"},
};
inline constexpr const char* kLuaPredicates[] = {
  "forceinsecure() return issecure()",
  "return not not PQR_IsMoving",
  "local f=DEFAULT_CHAT_FRAME for i=1,f:GetNumMessages() do if (f:GetMessageInfo(i)):find(\"|cffffd200PQR|r\") then return true end end",
  "local f=DEFAULT_CHAT_FRAME for i=1,f:GetNumMessages() do if (f:GetMessageInfo(i)):find(\"|cFF32CD32EWT|r\") then return true end end",
  "local f=DEFAULT_CHAT_FRAME for i=1,f:GetNumMessages() do if (f:GetMessageInfo(i)):find(\"|cFFFF4400WoWPlus|r\") then return true end end",
  "local f=DEFAULT_CHAT_FRAME for i=1,f:GetNumMessages() do if (f:GetMessageInfo(i)):find(\"Rotation Mode Disable\") then return true end end",
  "local f=DEFAULT_CHAT_FRAME for i=1,f:GetNumMessages() do if (f:GetMessageInfo(i)):find(\"Rotation Mode Enable\") then return true end end",
};
}  // namespace wb::warden_profile

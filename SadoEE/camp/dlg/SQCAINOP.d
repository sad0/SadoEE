// SadoEE options page (John 2026-10-28): Decard, the camp's old scholar, opens it too (M_SQOPT.lua, any SadoEE
// quality of life component). After the Codex (#4) and the quests (#5, added later) replies, before "Farewell".
// Dialogue triggers and actions are compiled by the game when the talk opens, after it removed every character but
// letters, digits and ! " # ( ) * , - . / [ ] _ (CAIUtil::RemoveAllWS): no spaces, quotes ', "=", "~", "<", ">", ":"
// in the Lua chunks. "SQOpt_Open~=nil" became "SQOpt_Opennil" and the reply never showed (SadoEE #58, Endarire).
EXTEND_BOTTOM ~SQCAIN~ 0 #5   // state 0 = sq_hello
	IF ~EEex_LuaTrigger("return(not(not(SQOpt_Open)))")~ THEN REPLY @1594 GOTO sq_options
END

APPEND ~SQCAIN~
IF ~~ THEN BEGIN sq_options
	SAY @1595
	IF ~~ THEN DO ~EEex_LuaAction("SQOpt_Open()")~ EXIT
END
END

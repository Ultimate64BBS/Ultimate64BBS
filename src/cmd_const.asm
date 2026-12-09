; cmd_const.asm - the constants of the command parser (cmd.asm and cmd_compile.asm)

CA_SCREEN = 1               ; show the screen named by the operand
CA_MODULE = 2               ; enter the module
CA_ENTRY  = 3               ; call an entry point of the current module
CA_BACK   = 4               ; leave the current menu
CA_HANGUP = 5               ; log off
CA_PFILE  = 7               ; start the PFile named by the operand (pfile.asm)
CA_AREA   = 8               ; enter the area named by the operand (MODULES/<module>/<NAME>.MEN, .ASC)
CA_TITLE  = 9               ; the prompt text of the area (not a command)
CA_FILE   = 13              ; the kind "file" of an entry: a text file to show (G-Files; not built yet)
CA_FOLDER = 15              ; the kind "folder" of an entry: a list of its own inside the area (not compiled: AREALST.OVL reads it)
CA_BASE   = 16              ; the kind "base" of an entry: a message base (AREALST.OVL enters it like a folder with n_fold = 2; MSGS.OVL shows it)
CA_ITEM   = $10             ; a numbered entry of the area: ITEM level kind NAME description. The action is CA_ITEM | the kind: CA_PFILE, CA_AREA or CA_FILE
CA_LIST   = 11              ; show the area again (art and numbered list)
CA_OFF    = 12              ; the name is switched off (a LOCAL line that hides the shipped command)
CA_SELECT = 6               ; select an item of the last list (the argument is its number)

CMD_NAMEMAX = 12
CMD_NAMES   = 8             ; names for one command
CMD_ARGMAX  = 40
CMD_OPMAX   = 40

ZP_CS = $F9                 ; text pointer
ZP_CT = $FB                 ; table pointer


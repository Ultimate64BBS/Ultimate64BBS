; cmd_const.asm - the constants of the command parser (cmd.asm and cmd_compile.asm)

CA_SCREEN = 1               ; show the screen named by the operand
CA_MODULE = 2               ; enter the module
CA_ENTRY  = 3               ; call an entry point of the current module
CA_BACK   = 4               ; leave the current menu
CA_HANGUP = 5               ; log off
CA_SELECT = 6               ; select an item of the last list (the argument is its number)

CMD_NAMEMAX = 12
CMD_NAMES   = 8             ; names for one command
CMD_ARGMAX  = 40
CMD_OPMAX   = 40

ZP_CS = $F9                 ; text pointer
ZP_CT = $FB                 ; table pointer


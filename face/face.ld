/* 2 LOAD + DYNAMIC, giống face gốc */
PHDRS { text PT_LOAD FILEHDR PHDRS; data PT_LOAD; dyn PT_DYNAMIC; }
SECTIONS {
  . = SIZEOF_HEADERS;
  .dynsym : { *(.dynsym) } :text
  .dynstr : { *(.dynstr) }
  .hash : { *(.hash) }
  .rel.dyn : { *(.rel*) }
  .text : { *(.text*) }
  .rodata : { *(.rodata*) }
  .data.rel.ro : { *(.data.rel.ro*) } :data
  .dynamic : { *(.dynamic) } :data :dyn
  .got : { *(.got*) } :data
  .data : { *(.data*) *(.bss*) *(COMMON) BYTE(0) } :data
}

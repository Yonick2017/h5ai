<?php
// Patch PECL rar-4.2.0 for PHP 8.4 compatibility:
// 1. Update zend_resolve_path() call signature (accepts zend_string* since PHP 8.1)
// 2. Declare return types for RarArchive::__toString(), RarArchive::getIterator(), and RarEntry::__toString()

function replace_exact(string $file, string $search, string $replace): void {
    $content = file_get_contents($file);
    if ($content === false) {
        fwrite(STDERR, "Failed to read {$file}\n");
        exit(1);
    }
    if (strpos($content, $search) === false) {
        fwrite(STDERR, "Pattern not found in {$file}\n");
        exit(1);
    }
    file_put_contents($file, str_replace($search, $replace, $content));
}

replace_exact(
    'rar_stream.c',
    "zend_string *arc_str = zend_resolve_path(tmp_archive, tmp_arch_len);\n"
    . "\t\t\tif (arc_str != NULL) {\n"
    . "\t\t\t\t*archive = estrndup(arc_str->val, arc_str->len);\n"
    . "\t\t\t} else {\n"
    . "\t\t\t\t*archive = NULL;\n"
    . "\t\t\t}\n"
    . "\t\t\tzend_string_release(arc_str);",
    "zend_string *tmp_arc_str = zend_string_init(tmp_archive, tmp_arch_len, 0);\n"
    . "\t\t\tzend_string *arc_str = zend_resolve_path(tmp_arc_str);\n"
    . "\t\t\tzend_string_release(tmp_arc_str);\n"
    . "\t\t\tif (arc_str != NULL) {\n"
    . "\t\t\t\t*archive = estrndup(arc_str->val, arc_str->len);\n"
    . "\t\t\t\tzend_string_release(arc_str);\n"
    . "\t\t\t} else {\n"
    . "\t\t\t\t*archive = NULL;\n"
    . "\t\t\t}"
);

replace_exact(
    'rararch.c',
    "static zend_function_entry php_rararch_class_functions[] = {",
    "ZEND_BEGIN_ARG_WITH_RETURN_TYPE_INFO_EX(arginfo_rararchive_tostring, 0, 0, IS_STRING, 0)\n"
    . "ZEND_END_ARG_INFO()\n\n"
    . "ZEND_BEGIN_ARG_WITH_RETURN_OBJ_INFO_EX(arginfo_rararchive_getiterator, 0, 0, Traversable, 0)\n"
    . "ZEND_END_ARG_INFO()\n\n"
    . "static zend_function_entry php_rararch_class_functions[] = {"
);

replace_exact(
    'rararch.c',
    "\tPHP_ME(rararch,\t\t\t\t\t__toString,\t\t\t\targinfo_rararchive_void,\t\tZEND_ACC_PUBLIC)",
    "\tPHP_ME(rararch,\t\t\t\t\t__toString,\t\t\t\targinfo_rararchive_tostring,\tZEND_ACC_PUBLIC)"
);

replace_exact(
    'rararch.c',
    "\tPHP_ME(rararch,\t\t\t\t\tgetIterator,\t\t\targinfo_rararchive_void,\t\tZEND_ACC_PUBLIC)",
    "\tPHP_ME(rararch,\t\t\t\t\tgetIterator,\t\t\targinfo_rararchive_getiterator,\tZEND_ACC_PUBLIC)"
);

replace_exact(
    'rarentry.c',
    "static zend_function_entry php_rar_class_functions[] = {",
    "ZEND_BEGIN_ARG_WITH_RETURN_TYPE_INFO_EX(arginfo_rarentry_tostring, 0, 0, IS_STRING, 0)\n"
    . "ZEND_END_ARG_INFO()\n\n"
    . "static zend_function_entry php_rar_class_functions[] = {"
);

replace_exact(
    'rarentry.c',
    "\tPHP_ME(rarentry,\t\t__toString,\t\t\targinfo_rar_void,\tZEND_ACC_PUBLIC)",
    "\tPHP_ME(rarentry,\t\t__toString,\t\t\targinfo_rarentry_tostring,\tZEND_ACC_PUBLIC)"
);

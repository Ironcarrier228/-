#!/usr/bin/env python3
"""
Минимальный сборщик Rojo-проекта: default.project.json -> .rbxlx (XML-плейс).

Запускается везде, где есть Python 3 — даже без установленного rojo.
Покрывает подмножество семантики Rojo, которое использует этот проект:
  - $className, $path (файл или директория), Name и остальные свойства;
  - суффиксы файлов: .server.luau -> Script, .client.luau -> LocalScript,
    bare .luau/.lua -> ModuleScript;
  - init.server.luau / init.client.luau / init.luau в директории — скрипт
    самого инстанса, соседние файлы — его дети;
  - перечисления (Technology и т.п.) пишутся числовыми токенами, как в rbxlx.

Использование:
  python3 tools/rojo_build.py [-o blackbor.rbxlx] [default.project.json]

Настоящий rojo (Windows x86_64, версия 7.3.0, MPL-2.0) лежит рядом:
  tools\\rojo.exe build default.project.json -o blackbor.rbxlx
  tools\\rojo.exe serve default.project.json
Исходники rojo: https://github.com/rojo-rbx/rojo
"""

import argparse
import json
import os
import secrets
import sys

XML_HEADER = (
	'<roblox xmlns:xmime="http://www.w3.org/2005/05/xmlmime" '
	'xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance" '
	'xsi:noNamespaceSchemaLocation="http://www.roblox.com/roblox.xsd" version="4">'
)

# суффиксы файлов -> класс инстанса (правила Rojo)
SUFFIX_CLASS = [
	('.server.luau', 'Script'),
	('.server.lua', 'Script'),
	('.client.luau', 'LocalScript'),
	('.client.lua', 'LocalScript'),
]
SCRIPT_CLASSES = {'Script', 'LocalScript', 'ModuleScript', 'ControlScript'}

# enum-свойства пишутся <token> с числовым значением (как в файлах rbxlx)
ENUM_TOKENS = {
	'Technology': {'Legacy': 0, 'Voxel': 1, 'Compatibility': 2, 'ShadowMap': 3, 'Future': 4},
}


def class_for_file(filename, explicit=None):
	"""Класс инстанса из явного $className или суффикса файла."""
	if explicit:
		return explicit
	low = filename.lower()
	for suf, cls in SUFFIX_CLASS:
		if low.endswith(suf):
			return cls
	return 'ModuleScript'  # bare .luau/.lua по правилам Rojo — ModuleScript


def stem(filename):
	"""Имя файла без суффикса скрипта и расширения."""
	low = filename.lower()
	for suf, _ in SUFFIX_CLASS:
		if low.endswith(suf):
			return filename[: -len(suf)]
	return os.path.splitext(filename)[0]


def is_script_file(filename):
	return filename.lower().endswith(('.luau', '.lua'))


class PlaceBuilder:
	def __init__(self):
		self.used_refs = set()

	def ref(self):
		while True:
			r = 'RBX' + secrets.token_hex(10).upper()
			if r not in self.used_refs:
				self.used_refs.add(r)
				return r

	@staticmethod
	def esc(s):
		return s.replace('&', '&amp;').replace('<', '&lt;').replace('>', '&gt;')

	@staticmethod
	def cdata(s):
		# защищаемся от случайного ']]>' внутри кода
		return s.replace(']]>', ']]]]><![CDATA[>')

	def prop_xml(self, key, value):
		if isinstance(value, bool):
			return '<bool name="%s">%s</bool>' % (key, 'true' if value else 'false')
		if isinstance(value, int):
			return '<int name="%s">%d</int>' % (key, value)
		if isinstance(value, float):
			return '<float name="%s">%r</float>' % (key, value)
		if key in ENUM_TOKENS and isinstance(value, str) and value in ENUM_TOKENS[key]:
			return '<token name="%s">%d</token>' % (key, ENUM_TOKENS[key][value])
		return '<string name="%s">%s</string>' % (key, self.esc(str(value)))

	def source_xml(self, source):
		return '<ProtectedString name="Source"><![CDATA[%s]]></ProtectedString>' % self.cdata(source)

	def item_xml(self, class_name, name, props, source, children_xml):
		lines = ['<Item class="%s" referent="%s">' % (class_name, self.ref()), '<Properties>']
		lines.append('<string name="Name">%s</string>' % self.esc(name))
		for key, value in props:
			lines.append(self.prop_xml(key, value))
		if source is not None:
			lines.append(self.source_xml(source))
		lines.append('</Properties>')
		lines.extend(children_xml)
		lines.append('</Item>')
		return lines

	# ---------- обход дерева проекта ----------

	def build_node(self, key, node):
		"""Один узел project.json -> список XML-строк инстанса."""
		if not isinstance(node, dict):
			raise ValueError('узел %r не является объектом' % key)
		class_name = node.get('$className')
		path = node.get('$path')
		name = node.get('Name', key)
		props = [(k, v) for k, v in node.items() if not k.startswith('$') and k != 'Name']
		# $properties — свойства инстанса (формат Rojo 7); раскладываем их в props
		extra_props = node.get('$properties')
		if isinstance(extra_props, dict):
			props.extend((k, v) for k, v in extra_props.items())

		source = None
		children_xml = []

		if path is None:
			# чистый инстанс из $className + детей
			children_xml = self.build_children(node)
			return self.item_xml(class_name or 'Folder', name, props, None, children_xml)

		if os.path.isfile(path):
			# $path на файл: скрипт/модуль с Source. Имя инстанса — от имени файла
			# (правило Rojo), если явно не задано свойством Name.
			with open(path, 'r', encoding='utf-8') as f:
				text = f.read()
			cls = class_for_file(os.path.basename(path), class_name)
			if cls in SCRIPT_CLASSES:
				source = text
			file_name = node.get('Name', stem(os.path.basename(path)))
			children_xml = self.build_children(node)
			return self.item_xml(cls, file_name, props, source, children_xml)

		if os.path.isdir(path):
			# $path на директорию: init.* — скрипт инстанса, остальные файлы — дети
			init_name, init_cls = self.find_init(path)
			if init_name:
				with open(os.path.join(path, init_name), 'r', encoding='utf-8') as f:
					source = f.read()
				cls = class_name or init_cls
			else:
				cls = class_name or 'Folder'
			dir_children = []
			for entry in sorted(os.listdir(path)):
				full = os.path.join(path, entry)
				if entry == init_name:
					continue
				if os.path.isdir(full):
					dir_children.extend(self.build_node(entry, {'$className': 'Folder', '$path': full}))
				elif is_script_file(entry):
					with open(full, 'r', encoding='utf-8') as f:
						text = f.read()
					child_cls = class_for_file(entry)
					dir_children.extend(self.item_xml(
						child_cls, stem(entry), [],
						text if child_cls in SCRIPT_CLASSES else None, [],
					))
			children_xml = dir_children + self.build_children(node)
			dir_name = node.get('Name', os.path.basename(os.path.normpath(path)))
			return self.item_xml(cls, dir_name, props, source, children_xml)

		raise ValueError('$path не найден: %s' % path)

	def find_init(self, directory):
		"""init-файл директории: (имя, класс) или (None, None)."""
		for init_name, init_cls in (
			('init.server.luau', 'Script'), ('init.server.lua', 'Script'),
			('init.client.luau', 'LocalScript'), ('init.client.lua', 'LocalScript'),
			('init.luau', 'ModuleScript'), ('init.lua', 'ModuleScript'),
		):
			if os.path.isfile(os.path.join(directory, init_name)):
				return init_name, init_cls
		return None, None

	def build_children(self, node):
		"""Встроенные дети узла (ключи-объекты без $-префикса)."""
		out = []
		for key, value in node.items():
			if key.startswith('$') or key == 'Name':
				continue
			if isinstance(value, dict):
				out.extend(self.build_node(key, value))
		return out

	def build(self, project_path):
		with open(project_path, 'r', encoding='utf-8') as f:
			project = json.load(f)
		tree = project.get('tree')
		if not isinstance(tree, dict):
			raise ValueError('в проекте нет узла "tree"')
		lines = [XML_HEADER]
		for key, value in tree.items():
			if key.startswith('$'):
				continue  # служебные ключи DataModel-корня ($className и т.п.)
			lines.extend(self.build_node(key, value))
		lines.append('</roblox>')
		return '\n'.join(lines)


def main(argv=None):
	parser = argparse.ArgumentParser(description='Сборка Rojo-проекта в .rbxlx без установленного rojo')
	parser.add_argument('project', nargs='?', default='default.project.json')
	parser.add_argument('-o', '--output', default=None, help='куда записать .rbxlx (по умолчанию stdout)')
	args = parser.parse_args(argv)

	builder = PlaceBuilder()
	xml = builder.build(args.project)
	if args.output:
		with open(args.output, 'w', encoding='utf-8', newline='\n') as f:
			f.write(xml)
		print('собрано:', args.output, '(%d байт)' % len(xml.encode('utf-8')))
	else:
		sys.stdout.write(xml)
	return 0


if __name__ == '__main__':
	sys.exit(main())
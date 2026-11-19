import 'dart:convert';
import 'dart:io';

import 'package:classroom_protocol/classroom_protocol.dart';
import 'package:test/test.dart';
import 'package:yaml/yaml.dart';

typedef Json = Map<String, Object?>;

final YamlMap spec = loadYaml(
  File('../spec/classroom-v1.asyncapi.yaml').readAsStringSync(),
) as YamlMap;
final Json samples = jsonDecode(
  File('../contract/contract-samples.json').readAsStringSync(),
) as Json;

YamlMap map(Object? value) => value! as YamlMap;
List<String> strings(Object? value) =>
    value == null ? const [] : (value as YamlList).cast<String>().toList();
YamlMap schemaNamed(String name) =>
    map(map(map(spec['components'])['schemas'])[name]);
String refName(YamlMap schema) => (schema[r'$ref']! as String).split('/').last;

class Shape {
  Shape(this.required, this.exactlyOne, this.properties);

  final Set<String> required;
  final List<String> exactlyOne;
  final Map<String, YamlMap> properties;
}

Shape? shapeOf(YamlMap schema, Json json) {
  if (schema.containsKey(r'$ref')) {
    return shapeOf(schemaNamed(refName(schema)), json);
  }
  if (schema.containsKey('oneOf') && !schema.containsKey('type')) {
    for (final option in schema['oneOf'] as YamlList) {
      final variant = schemaNamed(refName(map(option)));
      final consts = map(variant['properties']).entries
          .where((entry) => map(entry.value).containsKey('const'));
      if (consts.every(
        (entry) => json[entry.key as String] == map(entry.value)['const'],
      )) {
        return shapeOf(variant, json);
      }
    }
    return null;
  }
  if (schema['type'] != 'object' || !schema.containsKey('properties')) {
    return null;
  }
  return Shape(
    strings(schema['required']).toSet(),
    [
      for (final option in (schema['oneOf'] as YamlList?) ?? YamlList())
        ...strings(map(option)['required']),
    ],
    {
      for (final entry in map(schema['properties']).entries)
        entry.key as String: map(entry.value),
    },
  );
}

Shape frameShape(String type) {
  final message = map(map(spec['components'])['messages']).values
      .map(map)
      .firstWhere((m) => m['name'] == type);
  final parts =
      map(schemaNamed(refName(map(message['payload']))))['allOf'] as YamlList;
  final envelope = refName(map(parts[0]));
  final own = map(parts[1]);
  return Shape(
    {
      'v',
      'type',
      'id',
      'lessonId',
      'sentAt',
      'body',
      if (envelope == 'ClientEnvelope') 'seq',
      if (envelope == 'HubEventEnvelope') 'rev',
      ...strings(own['required']),
    },
    const [],
    {'body': map(map(own['properties'])['body'])},
  );
}

List<(List<Object>, bool)> removals(Json json, Shape shape, List<Object> path) {
  final result = <(List<Object>, bool)>[];
  for (final key in json.keys) {
    final present = shape.exactlyOne.where(
      (name) => name != key && json.containsKey(name),
    );
    final reject =
        shape.required.contains(key) ||
        (shape.exactlyOne.contains(key) && present.isEmpty);
    result.add(([...path, key], reject));
    final schema = shape.properties[key];
    final value = json[key];
    if (schema == null) continue;
    if (value is Map<String, Object?>) {
      final child = shapeOf(schema, value);
      if (child != null) result.addAll(removals(value, child, [...path, key]));
    } else if (value is List &&
        value.isNotEmpty &&
        value.first is Map<String, Object?>) {
      final items = schema['items'];
      final child = items == null
          ? null
          : shapeOf(map(items), value.first as Json);
      if (child != null) {
        result.addAll(removals(value.first as Json, child, [...path, key, 0]));
      }
    }
  }
  return result;
}

Json without(Json frame, List<Object> path) {
  final copy = jsonDecode(jsonEncode(frame)) as Json;
  Object? node = copy;
  for (final step in path.take(path.length - 1)) {
    node = node is List ? node[step as int] : (node! as Json)[step as String];
  }
  (node! as Json).remove(path.last);
  return copy;
}

void main() {
  for (final scenario
      in (samples['scenarios']! as List<Object?>).cast<Json>()) {
    final frames = (scenario['frames']! as List<Object?>).cast<Json>();
    for (var i = 0; i < frames.length; i++) {
      final item = frames[i];
      final frame = item['frame']! as Json;
      final type = frame['type']! as String;
      Json? parse(Json json) {
        final parsed = item['dir'] == 'student_to_hub'
            ? ClientFrame.fromJson(json)?.toJson()
            : HubFrame.fromJson(json)?.toJson();
        return parsed == null ? null : jsonDecode(jsonEncode(parsed)) as Json;
      }

      test('${scenario['name']} #$i $type：删字段的结果和 schema 一致', () {
        final cases = removals(frame, frameShape(type), const []);
        expect(cases, isNotEmpty);
        for (final (path, reject) in cases) {
          final mutated = without(frame, path);
          if (reject) {
            expect(
              () => parse(mutated),
              throwsFormatException,
              reason: '删掉 ${path.join('.')} 应该拒绝',
            );
          } else {
            expect(
              parse(mutated),
              equals(mutated),
              reason: '删掉可选的 ${path.join('.')} 应该照常解析',
            );
          }
        }
      });
    }
  }
}

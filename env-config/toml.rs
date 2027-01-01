//! Renders the TOML of a config file.

use std::collections::BTreeMap;

#[derive(Default)]
pub struct Table {
    values: BTreeMap<String, String>,
    tables: BTreeMap<String, Self>,
    arrays: BTreeMap<String, BTreeMap<u32, Self>>,
}

impl Table {
    /// Sets a dotted key, in which a number follows the name of an array.
    pub fn set(&mut self, key: &str, value: String) {
        let Some((name, rest)) = key.split_once('.') else {
            self.values.insert(key.to_owned(), value);
            return;
        };

        if let Some((index, rest)) = rest.split_once('.')
            && let Ok(index) = index.parse()
        {
            let array = self.arrays.entry(name.to_owned()).or_default();
            array.entry(index).or_default().set(rest, value);
        } else {
            let table = self.tables.entry(name.to_owned()).or_default();
            table.set(rest, value);
        }
    }

    pub fn render(&self, path: &str, out: &mut String) {
        for (key, value) in &self.values {
            out.extend([key, " = ", value, "\n"]);
        }

        for (name, table) in &self.tables {
            out.extend(["[", path, name, "]\n"]);
            table.render(&format!("{path}{name}."), out);
        }

        for (name, array) in &self.arrays {
            for table in array.values() {
                out.extend(["[[", path, name, "]]\n"]);
                table.render(&format!("{path}{name}."), out);
            }
        }
    }
}

pub fn quote(value: &str) -> String {
    let mut out = String::from('"');

    for c in value.chars() {
        match c {
            '"' | '\\' => out.extend(['\\', c]),
            c if c.is_control() => out.extend(format!("\\u{:04X}", u32::from(c)).chars()),
            c => out.push(c),
        }
    }

    out + "\""
}

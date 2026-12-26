use std::path::Path;

use mlua::LuaSerdeExt;

use super::package::scan;
use crate::sandbox::{PluginSource, load_plugin};

#[test]
fn the_tracker_loads_and_draws_in_the_real_sandbox() {
    let folder = Path::new(env!("CARGO_MANIFEST_DIR")).join("../../plugins");
    let data = std::env::temp_dir().join(format!("gim-tracker-{}", std::process::id()));
    let (packages, problems) = scan(&folder, &data);
    assert_eq!(problems, Vec::<String>::new());
    let package = packages
        .iter()
        .find(|package| package.id == "group_ironmen_tracker")
        .expect("the tracker is in the plugins folder");
    assert!(package.consent.is_some(), "web requests need a consent text");
    let source = PluginSource {
        dir: &package.dir,
        main: &package.main,
        modules: package.modules.clone(),
        sdk_dir: None,
        settings: &package.settings,
        data: package.data.clone(),
    };
    let (lua, plugin) = load_plugin(source, None, |_| (), || Ok(()), |_| Ok(())).unwrap();
    let plugin = plugin.as_table().expect("main.luau returns Plugin.new(...)");
    assert!(plugin.contains_key("update").unwrap());
    let render: mlua::Function = plugin.get("render").unwrap();
    let (items, _): (mlua::Value, mlua::Table) = render.call(()).unwrap();
    let items: Vec<decode::plugins::Item> = lua.from_value(items).unwrap();
    let items = decode::plugins::checked(items).unwrap();
    assert!(items.len() > 5, "the panel asks for the group: {items:?}");
}

use mlua::prelude::*;
fn main() -> LuaResult<()> {
    let args: Vec<String> = std::env::args().collect();
    let lua = Lua::new();
    let path = &args[1];
    let src = std::fs::read_to_string(path).expect("read");
    let argt = lua.create_table()?;
    for (i,a) in args.iter().skip(2).enumerate() { argt.set(i+1, a.clone())?; }
    lua.globals().set("arg", argt)?;
    // readfile helper for module loading
    lua.globals().set("readfile", lua.create_function(|_, p: String| Ok(std::fs::read_to_string(p).ok()))?)?;
    lua.globals().set("loadstring", lua.create_function(|l, (s, name): (String, Option<String>)| {
        match l.load(&s).set_name(name.unwrap_or("chunk".into())).into_function() {
            Ok(f) => Ok((Some(f), None)), Err(e) => Ok((None, Some(e.to_string()))) }
    })?)?;
    lua.globals().set("compilecheck", lua.create_function(|l, (s, name): (String, String)| {
        match l.load(&s).set_name(name).into_function() { Ok(_) => Ok(None::<String>), Err(e) => Ok(Some(e.to_string())) }
    })?)?;
    lua.load(&src).set_name(path.as_str()).exec()?;
    Ok(())
}

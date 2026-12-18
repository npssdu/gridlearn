-- GridLearn: quita el permiso público de ejecutar public.rls_auto_enable().
--
-- Supabase crea esta función en los proyectos nuevos. La usa el event trigger
-- `ensure_rls` para activar RLS en cada tabla nueva de `public`, y conviene
-- mantenerla. Pero es SECURITY DEFINER y estaba expuesta por la API
-- (/rest/v1/rpc/rls_auto_enable) a anon y authenticated, lo que marca el
-- asesor de seguridad (lints 0028 y 0029).
--
-- Los event triggers no comprueban el permiso EXECUTE al dispararse, así que
-- revocarlo no cambia su funcionamiento. Si la función no existe (por ejemplo,
-- en una base local), no se hace nada.

do $$
begin
  if to_regprocedure('public.rls_auto_enable()') is not null then
    revoke execute on function public.rls_auto_enable() from public, anon, authenticated;
  end if;
end;
$$;

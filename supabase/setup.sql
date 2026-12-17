-- Tronador · Agente de consultas con RAG (demo académica)
-- Ejecutar una sola vez en Supabase > SQL Editor.
-- Crea la tabla vectorial y la función de búsqueda por similitud que usa el nodo
-- "Supabase Vector Store" de n8n (formato estándar de LangChain).

create extension if not exists vector;

-- Cohere embed-multilingual-v3.0 devuelve vectores de 1024 dimensiones.
create table if not exists documents (
  id bigserial primary key,
  content text,
  metadata jsonb,
  embedding vector(1024)
);

-- Índice HNSW para búsqueda rápida por similitud coseno.
create index if not exists documents_embedding_idx
  on documents using hnsw (embedding vector_cosine_ops);

-- Búsqueda por similitud coseno.
create or replace function match_documents (
  query_embedding vector(1024),
  match_count int default null,
  filter jsonb default '{}'
) returns table (
  id bigint,
  content text,
  metadata jsonb,
  similarity float
)
language plpgsql
as $$
#variable_conflict use_column
begin
  return query
  select
    id,
    content,
    metadata,
    1 - (documents.embedding <=> query_embedding) as similarity
  from documents
  where metadata @> filter
  order by documents.embedding <=> query_embedding
  limit match_count;
end;
$$;

-- En los proyectos nuevos de Supabase, las tablas creadas por SQL no quedan
-- accesibles automáticamente para la clave secreta (rol service_role) que usa n8n.
grant usage on schema public to service_role;
grant all on table public.documents to service_role;
grant usage, select on sequence public.documents_id_seq to service_role;
grant execute on function public.match_documents(vector, int, jsonb) to service_role;

-- Seguridad: RLS activado. La clave publicable (anon) no puede leer la tabla;
-- n8n usa la clave secreta, que no está sujeta a RLS.
alter table public.documents enable row level security;

#!/bin/bash


# Set custom theme for dialog
cd "$(dirname "$0")"
STORAGE_PATH="./storage"
CURR_DB=""
TEMP_FILE=$(mktemp)

# Cleanup on exit
trap "rm -f $TEMP_FILE" EXIT

# Ensure directories exist
mkdir -p "$STORAGE_PATH"

function show_error {
    dialog --title "Error" --msgbox "$1" 10 50
}

function show_info {
    dialog --title "Info" --msgbox "$1" 10 50
}

function get_input {
    dialog --title "$1" --inputbox "$2" 10 50 2> "$TEMP_FILE"
    return $?
}

function create_database {
    if get_input "Create Database" "Enter DB name:"; then
        db_name=$(cat "$TEMP_FILE")
        if [[ -z "$db_name" ]]; then
            show_error "Database name cannot be empty"
            return
        fi
        
        if [[ ! $db_name =~ ^[a-zA-Z0-9_]+$ ]]; then
            show_error "Invalid name. Use alphanumeric and underscores only."
            return
        fi

        if [[ -d "$STORAGE_PATH/$db_name" ]]; then
            show_error "Database already exists"
        else
            mkdir -p "$STORAGE_PATH/$db_name"
            show_info "Database $db_name created"
        fi
    fi
}

function list_databases {
    if [ -z "$(ls -A $STORAGE_PATH)" ]; then
        show_info "No databases found."
    else
        ls -1 "$STORAGE_PATH" > "$TEMP_FILE"
        dialog --title "List DBs" --textbox "$TEMP_FILE" 20 50
    fi
}

function connect_database {
    dbs=$(ls "$STORAGE_PATH")
    if [ -z "$dbs" ]; then
        show_error "No databases to connect to."
        return
    fi
    
    options=()
    i=1
    declare -A db_map
    
    while read -r db; do
        options+=("$db" "")
    done <<< "$dbs"

    dialog --title "Connect to DB" --menu "Select Database:" 20 50 10 "${options[@]}" 2> "$TEMP_FILE"
    
    if [ $? -eq 0 ]; then
        selected_db=$(cat "$TEMP_FILE")
        CURR_DB=$selected_db
        show_info "Connected to $CURR_DB"
        return 0
    else 
        return 1
    fi
}

function drop_database {
    dbs=$(ls "$STORAGE_PATH")
    if [ -z "$dbs" ]; then
        show_error "No databases available."
        return
    fi
    
    options=()
    while read -r db; do
        options+=("$db" "")
    done <<< "$dbs"

    dialog --title "Drop DB" --menu "Select Database to DROP:" 20 50 10 "${options[@]}" 2> "$TEMP_FILE"
    
    if [ $? -eq 0 ]; then
        selected_db=$(cat "$TEMP_FILE")
        dialog --title "Confirm" --yesno "Are you sure you want to delete '$selected_db'?" 10 50
        if [ $? -eq 0 ]; then
            rm -r "${STORAGE_PATH:?}/${selected_db:?}"
            show_info "Database $selected_db dropped"
            if [[ "$CURR_DB" == "$selected_db" ]]; then
                CURR_DB=""
            fi
        fi
    fi
}

function create_table {
    if get_input "Create Table" "Enter Table name:"; then
        table_name=$(cat "$TEMP_FILE")
        
        if [[ -z "$table_name" ]]; then
             show_error "Table name cannot be empty"
             return 1
        fi
        
        if [ -f "$STORAGE_PATH/$CURR_DB/$table_name" ]; then
            show_error "Table $table_name already exists"
        else
            if [[ ! $table_name =~ ^[a-zA-Z_][a-zA-Z0-9_]*$ ]]; then
                show_error "Invalid table name"
                return 1
            fi
            
            touch "$STORAGE_PATH/$CURR_DB/$table_name"
            
            if get_input "Columns" "Enter columns names separated by '|':"; then
                columns=$(cat "$TEMP_FILE")
                IFS='|' read -r -a col_array <<< "$columns"
                typeset -a col_types
                
                for ((i=0; i<${#col_array[@]}; i++)); do
                    while true; do
                        dialog --title "Column Type" --menu "Select type for ${col_array[i]}" 15 50 2 \
                        "number" "numerical values" \
                        "string" "alphanumeric values" 2> "$TEMP_FILE"
                        
                        if [ $? -ne 0 ]; then
                            # Cancelled creation
                            rm "$STORAGE_PATH/$CURR_DB/$table_name"
                            return 1
                        fi
                        
                        type=$(cat "$TEMP_FILE")
                        col_types+=("$type")
                        break
                    done
                done
                
                pk=""
                while true; do
                    options=()
                    for col in "${col_array[@]}"; do
                        options+=("$col" "")
                    done
                    
                    dialog --title "Primary Key" --menu "Select Primary Key:" 20 50 10 "${options[@]}" 2> "$TEMP_FILE"
                    
                    if [ $? -ne 0 ]; then
                        rm "$STORAGE_PATH/$CURR_DB/$table_name"
                        return 1
                    fi
                    
                    pk=$(cat "$TEMP_FILE")
                    break
                done

                echo "${columns}" > "$STORAGE_PATH/$CURR_DB/$table_name"
                (IFS='|'; echo "${col_types[*]}") >> "$STORAGE_PATH/$CURR_DB/$table_name"
                echo "$pk" >> "$STORAGE_PATH/$CURR_DB/$table_name"
                show_info "Table $table_name created"
            fi
        fi
    fi
}

function list_tables {
    ls "$STORAGE_PATH/$CURR_DB" > "$TEMP_FILE"
    if [ ! -s "$TEMP_FILE" ]; then
        show_info "No tables found"
    else
        dialog --title "List Tables" --textbox "$TEMP_FILE" 20 50
    fi
}

function drop_table {
    tables=$(ls "$STORAGE_PATH/$CURR_DB")
    if [ -z "$tables" ]; then
        show_error "No tables to drop."
        return
    fi
    
    options=()
    while read -r tbl; do
        options+=("$tbl" "")
    done <<< "$tables"

    dialog --title "Drop Table" --menu "Select Table to Drop:" 20 50 10 "${options[@]}" 2> "$TEMP_FILE"
    
    if [ $? -eq 0 ]; then
        table_name=$(cat "$TEMP_FILE")
        dialog --title "Confirm" --yesno "Are you sure you want to delete '$table_name'?" 10 50
        if [ $? -eq 0 ]; then
            rm "$STORAGE_PATH/$CURR_DB/$table_name"
            show_info "Table $table_name dropped"
        fi
    fi
}
function insert_record {
    tables=$(ls "$STORAGE_PATH/$CURR_DB")
    if [ -z "$tables" ]; then show_error "No tables."; return; fi
    options=()
    while read -r tbl; do options+=("$tbl" ""); done <<< "$tables"
    
    dialog --title "Insert into Table" --menu "Select Table:" 20 50 10 "${options[@]}" 2> "$TEMP_FILE"
    if [ $? -ne 0 ]; then return; fi
    table_name=$(cat "$TEMP_FILE")

    fields_line=$(sed -n '1p' "$STORAGE_PATH/$CURR_DB/$table_name")
    types_line=$(sed -n '2p' "$STORAGE_PATH/$CURR_DB/$table_name")
    pk_col=$(sed -n '3p' "$STORAGE_PATH/$CURR_DB/$table_name")

    IFS='|' read -r -a fields <<< "$fields_line"
    IFS='|' read -r -a col_types <<< "$types_line"
    
    typeset -a values
    
    for ((i=0;i<${#fields[@]};i++)){
        col_name="${fields[$i]}"
        col_type="${col_types[$i]}"
        
        while true; do
            if ! get_input "Insert Data" "Enter $col_name ($col_type):"; then return; fi
            value=$(cat "$TEMP_FILE")
            
            if [ "$value" == "" ]; then show_error "Value cannot be empty"; continue; fi
            if [[ "$value" == *"|"* ]]; then show_error "Value cannot contain '|'"; continue; fi

            if [[ "$col_type" == "number" ]]; then
                if [[ ! "$value" =~ ^[+-]?[0-9]+([.][0-9]+)?$ ]]; then
                    show_error "Invalid input. Expected number."
                    continue
                fi
            fi

            if [[ "$col_name" == "$pk_col" ]]; then
                 if cut -d'|' -f$((i+1)) "$STORAGE_PATH/$CURR_DB/$table_name" | tail -n +4 | grep -Fxq "$value"; then
                     show_error "Primary Key must be unique. Value '$value' already exists."
                     continue
                 fi
            fi
            
            values+=("$value")
            break
        done
    }
    (IFS='|'; echo "${values[*]}") >> "$STORAGE_PATH/$CURR_DB/$table_name" 
    show_info "Record inserted successfully"
}

function select_from_table {
    tables=$(ls "$STORAGE_PATH/$CURR_DB")
    if [ -z "$tables" ]; then show_error "No tables."; return; fi
    options=()
    while read -r tbl; do options+=("$tbl" ""); done <<< "$tables"
    
    dialog --title "Select from Table" --menu "Select Table:" 20 50 10 "${options[@]}" 2> "$TEMP_FILE"
    if [ $? -ne 0 ]; then return; fi
    table_name=$(cat "$TEMP_FILE")

    IFS='|' read -r -a fields <<< "$(sed -n '1p' "$STORAGE_PATH/$CURR_DB/$table_name")"
    declare -A fields_index_map
    for ((i=0;i<${#fields[@]};i++)){
        fields_index_map[${fields[$i]}]="$((i+1))"
    }

    checklist_options=()
    for f in "${fields[@]}"; do
        checklist_options+=("$f" "" "OFF")
    done
    checklist_options=("ALL" "Select All Columns" "OFF" "${checklist_options[@]}")

    while true; do
        dialog --title "Columns" --checklist "Select columns to show (Space to select):" 20 50 10 "${checklist_options[@]}" 2> "$TEMP_FILE" || return
        selected_cols_str=$(tr -d '"' < "$TEMP_FILE")
        [[ -n "$selected_cols_str" ]] && break
        show_error "At least one column must be selected."
    done

    if [[ " $selected_cols_str " == *" ALL "* ]]; then
        selected_cols_str="${fields[*]}"
    fi
    
    selected_cols_str="${selected_cols_str//\"/}"
    
    typeset -a selected_fields_indices
     
    # If using checklist, we have names. Map to indices.
    read -r -a selected_cols_array <<< "$selected_cols_str"
    for col in "${selected_cols_array[@]}"; do
        selected_fields_indices+=("${fields_index_map[$col]}")
    done
    

    # WHERE Clause
    # Simple menu to pick column for WHERE
    where_options=("None" "Skip Where Clause")
    for f in "${fields[@]}"; do
        where_options+=("$f" "")
    done
    
    dialog --title "Where Clause" --menu "Filter by column?" 20 60 10 "${where_options[@]}" 2> "$TEMP_FILE"
    if [ $? -ne 0 ]; then return; fi
    where_column=$(cat "$TEMP_FILE")

    field_to_check=1
    where_value="*"
    
    if [[ "$where_column" != "None" ]]; then
        field_to_check=${fields_index_map[$where_column]}
        if get_input "Where Value" "Enter value for $where_column:"; then
            where_value=$(cat "$TEMP_FILE")
        else
            return # canceled
        fi
    fi

    # BUILD AWK
    # Construct indices string
    indices_list=$(IFS=' '; echo "${selected_fields_indices[*]}")
    
    awk -F'|' -v f2c="$field_to_check" -v wv="$where_value" -v sf="$indices_list" -v output_file="$TEMP_FILE" '
        BEGIN { n = split(sf, sel, " "); OFS="|"; }
        NR == 1 {
            for (i = 1; i <= n; i++) {
                printf "%s%s", $(sel[i]), (i == n ? "\n" : OFS)
            }
            next
        }
        NR < 4 { next }
        ((wv == "*") || ($f2c == wv)) {
             for (i = 1; i <= n; i++) {
                printf "%s%s", $(sel[i]), (i == n ? "\n" : OFS)
            }
        }' "$STORAGE_PATH/$CURR_DB/$table_name" | column -t -s "|" > "$TEMP_FILE"

    dialog --title "Results" --textbox "$TEMP_FILE" 20 80
}

function update_table {
    tables=$(ls "$STORAGE_PATH/$CURR_DB")
    if [ -z "$tables" ]; then show_error "No tables."; return; fi
    options=()
    while read -r tbl; do options+=("$tbl" ""); done <<< "$tables"
    
    dialog --title "Update Table" --menu "Select Table:" 20 50 10 "${options[@]}" 2> "$TEMP_FILE"
    if [ $? -ne 0 ]; then return; fi
    table_name=$(cat "$TEMP_FILE")
    
    fields_line=$(sed -n '1p' "$STORAGE_PATH/$CURR_DB/$table_name")
    types_line=$(sed -n '2p' "$STORAGE_PATH/$CURR_DB/$table_name")
    pk_col=$(sed -n '3p' "$STORAGE_PATH/$CURR_DB/$table_name")

    IFS='|' read -r -a fields <<< "$fields_line"
    IFS='|' read -r -a col_types <<< "$types_line"

    options=()
    for f in "${fields[@]}"; do options+=("$f" ""); done
    dialog --title "Condition" --menu "Select Condition Column:" 20 50 10 "${options[@]}" 2> "$TEMP_FILE" || return
    cond_col=$(cat "$TEMP_FILE")
    
    # Find index
    for ((i=0;i<${#fields[@]};i++)){
        if [[ "${fields[$i]}" == "$cond_col" ]]; then
            cond_col_index=$((i+1))
            break
        fi
    }

    if ! get_input "Condition Value" "Enter Condition Value:"; then return; fi
    cond_val=$(cat "$TEMP_FILE")
    
    dialog --title "Set Column" --menu "Select Column to Update:" 20 50 10 "${options[@]}" 2> "$TEMP_FILE" || return
    set_col=$(cat "$TEMP_FILE")
    
    for ((i=0;i<${#fields[@]};i++)){
         if [[ "${fields[$i]}" == "$set_col" ]]; then
            set_col_index=$((i+1))
            set_col_type="${col_types[$i]}"
            break
        fi
    }

    if ! get_input "New Value" "Enter New Value ($set_col_type):"; then return; fi
    new_val=$(cat "$TEMP_FILE")
    
    if [[ "$set_col_type" == "number" ]]; then
        if [[ ! "$new_val" =~ ^[+-]?[0-9]+([.][0-9]+)?$ ]]; then
            show_error "Invalid input. Expected number."
            return 
        fi
    fi

    if [[ "$set_col" == "$pk_col" ]]; then
        if cut -d'|' -f1,"$set_col_index" "$STORAGE_PATH/$CURR_DB/$table_name" | tail -n +4 | grep -qx "0|$new_val"; then
             show_error "Primary Key must be unique. Value '$new_val' already exists."
             return
        fi
    fi

    awk -v cidx="$cond_col_index" -v cval="$cond_val" -v sidx="$set_col_index" -v sval="$new_val" '
    BEGIN { FS="|"; OFS="|" }
    NR <= 3 { print $0; next }
    ($cidx == cval) { $sidx = sval }
    { print $0 }
    ' "$STORAGE_PATH/$CURR_DB/$table_name" > "$STORAGE_PATH/$CURR_DB/$table_name.tmp" && mv "$STORAGE_PATH/$CURR_DB/$table_name.tmp" "$STORAGE_PATH/$CURR_DB/$table_name"

    show_info "Table updated successfully"
}

function delete_rows {
    tables=$(ls "$STORAGE_PATH/$CURR_DB")
    if [ -z "$tables" ]; then show_error "No tables."; return; fi
    options=()
    while read -r tbl; do options+=("$tbl" ""); done <<< "$tables"
    
     dialog --title "Delete Rows" --menu "Select Table:" 20 50 10 "${options[@]}" 2> "$TEMP_FILE" || return
    table_name=$(cat "$TEMP_FILE")
    
    fields_line=$(sed -n '1p' "$STORAGE_PATH/$CURR_DB/$table_name")
    IFS='|' read -r -a fields <<< "$fields_line"

    options=()
    for f in "${fields[@]}"; do options+=("$f" ""); done
    dialog --title "Condition" --menu "Select Condition Column to Delete By:" 20 50 10 "${options[@]}" 2> "$TEMP_FILE" || return
    cond_col=$(cat "$TEMP_FILE")
    
    for ((i=0;i<${#fields[@]};i++)){
        if [[ "${fields[$i]}" == "$cond_col" ]]; then
            cond_col_index=$((i+1))
            break
        fi
    }

    if ! get_input "Condition Value" "Enter Condition Value:"; then return; fi
    cond_val=$(cat "$TEMP_FILE")

    awk -v cidx="$cond_col_index" -v cval="$cond_val" '
    BEGIN { FS="|"; OFS="|" }
    NR <= 3 { print $0; next }
    ($cidx != cval) { print $0 }
    ' "$STORAGE_PATH/$CURR_DB/$table_name" > "$STORAGE_PATH/$CURR_DB/$table_name.tmp" && mv "$STORAGE_PATH/$CURR_DB/$table_name.tmp" "$STORAGE_PATH/$CURR_DB/$table_name"
    
    show_info "Rows deleted successfully"
}

function get_table_info {
    tables=$(ls "$STORAGE_PATH/$CURR_DB")
    if [ -z "$tables" ]; then show_error "No tables."; return; fi
    options=()
    while read -r tbl; do options+=("$tbl" ""); done <<< "$tables"
    
    dialog --title "Table Info" --menu "Select Table:" 20 50 10 "${options[@]}" 2> "$TEMP_FILE" || return
    table_name=$(cat "$TEMP_FILE")
    
    fields_line=$(sed -n '1p' "$STORAGE_PATH/$CURR_DB/$table_name")
    types_line=$(sed -n '2p' "$STORAGE_PATH/$CURR_DB/$table_name")
    pk_col=$(sed -n '3p' "$STORAGE_PATH/$CURR_DB/$table_name")

    IFS='|' read -r -a fields <<< "$fields_line"
    IFS='|' read -r -a col_types <<< "$types_line"

    {
        echo "Table: $table_name"
        echo "----------------------"
        echo "Fields:"
        for ((i=0;i<${#fields[@]};i++)){
            echo "  ${fields[$i]}: ${col_types[$i]}"
        }
        echo "----------------------"
        echo "Primary Key: $pk_col"
    } > "$TEMP_FILE"
    
    dialog --title "Info: $table_name" --textbox "$TEMP_FILE" 20 50
}

function run_sql_query {
    # if get_input "Run SQL" "Enter SQL Query:"; then
    #     query=$(cat "$TEMP_FILE")
    #     # Ensure we pass just one query.
    #     echo "$query" | ./sql_parser.sh -t "$CURR_DB" > "$TEMP_FILE" 2>&1
    #     dialog --title "Command Result" --textbox "$TEMP_FILE" 20 60
    # fi
    clear
    ./sql_parser.sh "$CURR_DB" 
}


# ----------------------
# Logic Loops
# ----------------------

while true; do
    # Main Menu
    if [[ -z "$CURR_DB" ]]; then
        dialog --clear --title "Main Menu" \
            --menu "Manage Databases" 15 50 5 \
            "1" "Create DB" \
            "2" "List DBs" \
            "3" "Connect to DB" \
            "4" "Drop DB" \
            "5" "Exit" 2> "$TEMP_FILE"
            
        case $? in
            0)
                choice=$(cat "$TEMP_FILE")
                case $choice in
                    1) create_database ;;
                    2) list_databases ;;
                    3) connect_database ;;
                    4) drop_database ;;
                    5) clear; exit 0 ;;
                esac
                ;;
            *) clear; exit 0 ;; # Cancel/Esc
        esac
    else
        # Table Operations Menu (Connected)
        dialog --clear --title "DB: $CURR_DB" \
            --menu "Table Operations" 17 50 10 \
            "1" "Create Table" \
            "2" "List Tables" \
            "3" "Drop Table" \
            "4" "Insert into Table" \
            "5" "Select From Table" \
            "6" "Delete From Table" \
            "7" "Update Table" \
            "8" "Get Table Info" \
            "9" "Run SQL Query" \
            "10" "Back to Main Menu" 2> "$TEMP_FILE"
            
         case $? in
            0)
                choice=$(cat "$TEMP_FILE")
                case $choice in
                    1) create_table ;;
                    2) list_tables ;;
                    3) drop_table ;;
                    4) insert_record ;;
                    5) select_from_table ;;
                    6) delete_rows ;;
                    7) update_table ;;
                    8) get_table_info ;;
                    9) run_sql_query ;;
                    10) CURR_DB="" ;;
                esac
                ;;
            *) CURR_DB="" ;; # Cancel goes back to main menu
        esac
    fi
done
